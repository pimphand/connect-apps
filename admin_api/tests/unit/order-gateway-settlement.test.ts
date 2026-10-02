import { createHash } from 'node:crypto';

import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

const envMock = vi.hoisted(() => ({ MIDTRANS_SERVER_KEY: 'SB-Mid-server-uji' }));
vi.mock('@/env', () => ({ env: envMock }));

// Sisi dompet driver dipalsukan: yang diuji di sini adalah keputusan **order** (kapan lunas,
// apa yang ditulis), bukan penambahan saldonya (itu di `driver-wallet.test.ts`).
const creditDriver = vi.hoisted(() => vi.fn());
vi.mock('@/server/driver-wallet.service', () => ({
  chargeDriverPlatformFeeForCashOrder: vi.fn(),
  creditDriverEarningForPlatformOrder: creditDriver,
}));

import { enqueueDbResults, fakeDbMutations, fakeDbQueries, resetFakeDb } from './support/fake-db';

import { settleOrderFromGatewayNotification } from '@/server/payment.service';

const ORDER_ID = '55555555-5555-4555-8555-555555555555';
const PAYMENT_ID = '66666666-6666-4666-8666-666666666666';
const DRIVER_ID = '77777777-7777-4777-8777-777777777777';
const AMOUNT = 25_000;
const PAYMENT_URL = 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc';

function orderRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return { id: ORDER_ID, driverId: DRIVER_ID, paymentUrl: PAYMENT_URL, ...overrides };
}

function paymentRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return { id: PAYMENT_ID, orderId: ORDER_ID, amount: AMOUNT, status: 'pending', ...overrides };
}

function signatureFor(input: { statusCode: string; grossAmount: string }): string {
  return createHash('sha512')
    .update(`${ORDER_ID}${input.statusCode}${input.grossAmount}${envMock.MIDTRANS_SERVER_KEY}`)
    .digest('hex');
}

function notification(
  overrides: Partial<Parameters<typeof settleOrderFromGatewayNotification>[0]> = {},
) {
  const statusCode = '200';
  const grossAmount = `${AMOUNT}.00`;

  return {
    orderId: ORDER_ID,
    statusCode,
    grossAmount,
    signatureKey: signatureFor({ statusCode, grossAmount }),
    transactionStatus: 'settlement',
    ...overrides,
  };
}

/**
 * Pembayaran order lewat link Midtrans mengubah uang sungguhan menjadi saldo driver, jadi yang
 * diperiksa bukan bentuk balasannya melainkan tiga hal: baris `payments` benar-benar diklaim,
 * metode order berpindah ke `midtrans` (supaya penyelesaian tidak mendebit penumpang dua kali),
 * dan kredit driver hanya jalan saat ordernya sudah punya driver.
 */
describe('penyelesaian order dari notifikasi Midtrans', () => {
  beforeEach(() => {
    resetFakeDb();
    creditDriver.mockReset();
  });

  it('menandai pembayaran lunas, memindahkan metode ke midtrans, dan mengkredit driver', async () => {
    creditDriver.mockResolvedValue({ applied: true, amount: 23_000, balance: 23_000 });

    enqueueDbResults(
      [orderRow()], // baca order
      [paymentRow()], // baca baris pembayaran
      [{ id: PAYMENT_ID }], // klaim pending → paid
      [{ id: ORDER_ID }], // update metode order
    );

    const result = await settleOrderFromGatewayNotification(notification());

    expect(result).toMatchObject({ outcome: 'credited', balance: 23_000 });
    expect(creditDriver).toHaveBeenCalledWith(ORDER_ID);
    // Buktinya ada pernyataan update: status pembayaran dan metode order.
    expect(fakeDbQueries().filter((query) => query.op === 'update').length).toBe(2);

    // Klaim pembayaran **wajib** ikut mengubah `method` ke `midtrans`. Kalau tertinggal
    // `cash`/`connectpay`, daftar transaksi dashboard menampilkan metode lama dan
    // `settleOrderPayment` menyelesaikan uangnya dengan aturan yang salah.
    const claim = fakeDbMutations()[0];
    expect(claim?.method).toBe('set');
    expect(claim?.args[0]).toMatchObject({ status: 'paid', method: 'midtrans' });
  });

  it('notifikasi ulang tidak memproses dua kali, tetapi tetap menutup kredit yang tertinggal', async () => {
    creditDriver.mockResolvedValue({ applied: false, amount: 0, balance: 23_000 });

    enqueueDbResults(
      [orderRow()],
      [paymentRow({ status: 'paid' })],
      [], // klaim gagal: barisnya sudah bukan pending
    );

    const result = await settleOrderFromGatewayNotification(notification());

    expect(result.outcome).toBe('already_settled');
    // Kredit tetap dipanggil — idempoten, dan inilah yang menutup kegagalan percobaan pertama.
    expect(creditDriver).toHaveBeenCalledWith(ORDER_ID);
  });

  it('order yang tidak punya link pembayaran tidak bisa ditandai lunas', async () => {
    enqueueDbResults([orderRow({ paymentUrl: null })]);

    await expect(settleOrderFromGatewayNotification(notification())).rejects.toMatchObject({
      code: 'NOT_FOUND',
    });
    expect(creditDriver).not.toHaveBeenCalled();
  });

  it('nominal notifikasi yang berbeda dari tagihan ditolak', async () => {
    enqueueDbResults([orderRow()], [paymentRow({ amount: 10_000 })]);

    await expect(settleOrderFromGatewayNotification(notification())).rejects.toMatchObject({
      code: 'PAYMENT_AMOUNT_MISMATCH',
    });
  });

  it('menolak tanda tangan yang tidak sah sebelum menyentuh basis data', async () => {
    await expect(
      settleOrderFromGatewayNotification(notification({ signatureKey: 'palsu' })),
    ).rejects.toMatchObject({ code: 'INVALID_SIGNATURE' });

    expect(fakeDbQueries()).toHaveLength(0);
  });

  it('status pending tidak mengubah apa pun di order', async () => {
    enqueueDbResults([orderRow()]);

    const result = await settleOrderFromGatewayNotification(
      notification({ transactionStatus: 'pending' }),
    );

    expect(result).toMatchObject({ outcome: 'ignored', reason: 'pending' });
    expect(fakeDbQueries().filter((query) => query.op === 'update')).toHaveLength(0);
  });

  it('order yang dibayar sebelum dapat driver tetap lunas tanpa kredit', async () => {
    enqueueDbResults(
      [orderRow({ driverId: null })],
      [paymentRow()],
      [{ id: PAYMENT_ID }],
      [{ id: ORDER_ID }],
    );

    const result = await settleOrderFromGatewayNotification(notification());

    expect(result.outcome).toBe('credited');
    expect(creditDriver).not.toHaveBeenCalled();
  });
});
