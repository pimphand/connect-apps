import type { APIContext } from 'astro';
import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/env', () => ({ env: {} }));

// Ketiga penyelesai dipalsukan: yang diuji di sini adalah **pemilihan tabel** oleh webhook,
// bukan penambahan saldo/penandaan lunasnya (itu diuji di file masing-masing lewat jalur yang
// sama).
const settleDriver = vi.hoisted(() => vi.fn());
const settleCustomer = vi.hoisted(() => vi.fn());
const settleOrder = vi.hoisted(() => vi.fn());

vi.mock('@/server/driver-topup.service', () => ({
  settleDriverTopUpFromNotification: settleDriver,
}));
vi.mock('@/server/customer-topup.service', () => ({
  settleCustomerTopUpFromNotification: settleCustomer,
}));
vi.mock('@/server/payment.service', () => ({
  settleOrderFromGatewayNotification: settleOrder,
}));

vi.mock('@/lib/logging', () => ({
  logger: { debug: vi.fn(), info: vi.fn(), warn: vi.fn(), error: vi.fn() },
}));

import { AppError } from '@/lib/http/errors';

import { POST } from '@/pages/api/v1/webhooks/midtrans';

const NOT_FOUND = new AppError('NOT_FOUND', 404, 'Baris untuk notifikasi ini tidak ditemukan.');

function notification(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    order_id: '11111111-1111-4111-8111-111111111111',
    status_code: '200',
    gross_amount: '50000.00',
    signature_key: 'tanda-tangan',
    transaction_status: 'settlement',
    ...overrides,
  };
}

/** Menjalankan handler seperti Cloudflare: satu `Request` masuk, `Response` keluar. */
async function post(body: Record<string, unknown> = notification()) {
  const request = new Request('https://connect.test/api/v1/webhooks/midtrans', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });

  const response = await POST({ request } as unknown as APIContext);
  const json = (await response.json()) as { data: { outcome: string; reason?: string } };

  return { status: response.status, data: json.data };
}

/**
 * Notifikasi pembayaran Midtrans adalah **satu-satunya jalur yang menambah saldo dari uang
 * nyata**, dan satu endpoint melayani tiga tabel (top up driver, top up penumpang, pembayaran
 * order). Kalau pemilihan tabelnya salah, akibatnya berat di dua arah: notifikasi penumpang
 * tidak menambah saldo sama sekali, atau notifikasi yang tanda tangannya salah ditelan sebagai
 * "bukan milik kita".
 */
describe('webhook notifikasi Midtrans', () => {
  beforeEach(() => {
    settleDriver.mockReset();
    settleCustomer.mockReset();
    settleOrder.mockReset();
  });

  it('menambah saldo driver dari notifikasi yang membawa order_id-nya', async () => {
    settleDriver.mockResolvedValue({ outcome: 'credited', balance: 50_000 });

    const { status, data } = await post();

    expect(status).toBe(200);
    expect(data.outcome).toBe('credited');
    // Tabel lain tidak dicoba sama sekali: id uuid tidak mungkin ada di dua tabel.
    expect(settleCustomer).not.toHaveBeenCalled();
    expect(settleOrder).not.toHaveBeenCalled();
  });

  it('menambah saldo penumpang saat order_id bukan milik driver', async () => {
    settleDriver.mockRejectedValue(NOT_FOUND);
    settleCustomer.mockResolvedValue({ outcome: 'credited', balance: 50_000 });

    const { data } = await post();

    expect(settleCustomer).toHaveBeenCalledTimes(1);
    expect(settleOrder).not.toHaveBeenCalled();
    expect(data.outcome).toBe('credited');
  });

  it('menandai order lunas saat order_id bukan milik top up mana pun', async () => {
    settleDriver.mockRejectedValue(NOT_FOUND);
    settleCustomer.mockRejectedValue(NOT_FOUND);
    settleOrder.mockResolvedValue({ outcome: 'credited', balance: 20_000 });

    const { status, data } = await post();

    expect(status).toBe(200);
    expect(settleOrder).toHaveBeenCalledTimes(1);
    expect(data.outcome).toBe('credited');
  });

  it('order_id yang tidak dikenal dibalas 200 ignored, bukan 404', async () => {
    settleDriver.mockRejectedValue(NOT_FOUND);
    settleCustomer.mockRejectedValue(NOT_FOUND);
    settleOrder.mockRejectedValue(NOT_FOUND);

    const { status, data } = await post();

    // 404 akan membuat gateway mengirim ulang selamanya untuk id yang bukan milik kita.
    expect(status).toBe(200);
    expect(data.outcome).toBe('ignored');
    expect(data.reason).toBe('unknown_intent');
  });

  it('order_id yang bukan uuid langsung diabaikan tanpa menyentuh basis data', async () => {
    // Notifikasi percobaan Midtrans memakai id buatan seperti `payment_notif_test_…`.
    // Meng-query kolom uuid dengannya menghasilkan 500, bukan 200 — karena itu disaring dulu.
    const { status, data } = await post(
      notification({ order_id: 'payment_notif_test_G421715606_3dfb578a' }),
    );

    expect(status).toBe(200);
    expect(data.outcome).toBe('ignored');
    expect(settleDriver).not.toHaveBeenCalled();
    expect(settleCustomer).not.toHaveBeenCalled();
    expect(settleOrder).not.toHaveBeenCalled();
  });

  it('kegagalan yang belum diproses tidak ditelan sebagai "bukan milik kita"', async () => {
    settleDriver.mockRejectedValue(
      new AppError('INVALID_SIGNATURE', 401, 'Tanda tangan notifikasi pembayaran tidak valid.'),
    );

    // Tanda tangan yang salah harus naik ke middleware supaya terlihat di observability dan
    // dicoba ulang oleh gateway — bukan jatuh ke tabel lain lalu berakhir "ignored".
    await expect(post()).rejects.toMatchObject({ code: 'INVALID_SIGNATURE' });
    expect(settleCustomer).not.toHaveBeenCalled();
    expect(settleOrder).not.toHaveBeenCalled();
  });
});
