import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

vi.mock('@/env', () => ({ env: {} }));

// Hanya pembuatan tagihan ke gateway yang dipalsukan — yang diuji di sini adalah keputusan
// layanan (order mana yang boleh, apa yang disimpan), bukan jaringan ke Midtrans.
const createOrderPaymentCharge = vi.hoisted(() => vi.fn());

vi.mock('@/server/payment-gateway.service', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@/server/payment-gateway.service')>();
  return { ...actual, createOrderPaymentCharge };
});

import { isAppError } from '@/lib/http/errors';

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import { createOrderPaymentLink, getOrderPaymentInfo } from '@/server/payment.service';

const ORDER_ID = '44444444-4444-4444-8444-444444444444';
const AMOUNT = 25_000;
const PAYMENT_URL = 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc';

/**
 * Link pembayaran order menahan dua aturan penting: nominalnya **total order** (bukan angka yang
 * diketik staf), dan order yang sudah selesai/dibatalkan tidak boleh diberi tautan bayar —
 * keduanya sudah punya penyelesaian uangnya sendiri.
 */
describe('link pembayaran Midtrans per order', () => {
  beforeEach(() => {
    resetFakeDb();
    createOrderPaymentCharge.mockReset();
  });

  it('membuat tagihan untuk total order lalu menyimpan tautannya', async () => {
    createOrderPaymentCharge.mockResolvedValue({
      providerRef: 'snap-token',
      paymentUrl: PAYMENT_URL,
    });

    enqueueDbResults(
      [{ id: ORDER_ID, total: AMOUNT, status: 'pending' }],
      [{ paymentUrl: PAYMENT_URL }],
    );

    const url = await createOrderPaymentLink(ORDER_ID);

    expect(createOrderPaymentCharge).toHaveBeenCalledWith({ orderId: ORDER_ID, amount: AMOUNT });
    expect(url).toBe(PAYMENT_URL);
    // Buktinya tautannya benar-benar disimpan, bukan hanya dikembalikan.
    expect(fakeDbQueries().some((query) => query.op === 'update')).toBe(true);
  });

  it('menolak order yang sudah selesai sebelum menyentuh gateway', async () => {
    enqueueDbResults([{ id: ORDER_ID, total: AMOUNT, status: 'completed' }]);

    const error = await createOrderPaymentLink(ORDER_ID).catch((thrown: unknown) => thrown);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_PAYMENT_NOT_ALLOWED');
    // Tidak ada tagihan nyata yang dibuat untuk order yang tidak seharusnya ditagih.
    expect(createOrderPaymentCharge).not.toHaveBeenCalled();
  });

  it('order yang tidak ada dibalas NOT_FOUND', async () => {
    enqueueDbResults([]);

    await expect(createOrderPaymentLink(ORDER_ID)).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });

  it('membaca tautan dan status pembayaran yang sudah tersimpan untuk dashboard', async () => {
    enqueueDbResults([{ url: PAYMENT_URL, status: 'paid' }]);

    expect(await getOrderPaymentInfo(ORDER_ID)).toEqual({ url: PAYMENT_URL, status: 'paid' });
  });

  it('order yang belum pernah punya tautan mengembalikan null, bukan galat', async () => {
    enqueueDbResults([{ url: null, status: null }]);

    expect(await getOrderPaymentInfo(ORDER_ID)).toEqual({ url: null, status: null });
  });
});
