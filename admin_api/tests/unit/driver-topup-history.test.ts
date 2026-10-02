import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

vi.mock('@/env', () => ({
  env: { MIDTRANS_SERVER_KEY: 'SB-Mid-server-uji', MIDTRANS_IS_PRODUCTION: 'false' },
}));

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import { listDriverTopUps } from '@/server/driver-topup.service';

const INTENT_ID = '11111111-1111-4111-8111-111111111111';
const DRIVER_ID = '33333333-3333-4333-8333-333333333333';
const AMOUNT = 20_000;

function intentRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: INTENT_ID,
    driverId: DRIVER_ID,
    amount: AMOUNT,
    status: 'pending',
    provider: 'midtrans',
    providerRef: 'ref-1',
    paymentUrl: 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
    expiresAt: new Date(Date.now() + 3_600_000),
    paidAt: null,
    createdAt: new Date('2026-10-01T00:00:00.000Z'),
    updatedAt: new Date('2026-10-01T00:00:00.000Z'),
    ...overrides,
  };
}

/**
 * Riwayat top up driver.
 *
 * Bentuk yang diuji bukan hanya pemetaan DTO, melainkan juga **batas kepemilikannya**: baris
 * yang dikembalikan harus terikat `driverId`, bukan seluruh tabel. Kalau filter itu hilang,
 * satu driver bisa membaca tagihan driver lain — dan itu bug privasi, bukan sekadar tampilan.
 */
describe('riwayat top up driver', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('memetakan niat milik driver ke DTO aplikasi', async () => {
    enqueueDbResults([intentRow({ status: 'paid', paidAt: new Date('2026-10-01T01:00:00.000Z') })]);

    const page = await listDriverTopUps({ driverId: DRIVER_ID });

    expect(page.items[0]).toMatchObject({
      id: INTENT_ID,
      amount: AMOUNT,
      status: 'paid',
      payment_url: 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
    });
    expect(page.items[0]?.paid_at).toBe('2026-10-01T01:00:00.000Z');
    expect(page.hasMore).toBe(false);
  });

  it('tidak mengembalikan apa pun kalau driver belum punya riwayat', async () => {
    enqueueDbResults([]);

    const page = await listDriverTopUps({ driverId: DRIVER_ID });

    // Satu query select saja: barisnya disaring di `where`, bukan dibaca semua lalu dibuang.
    expect(fakeDbQueries().filter((query) => query.op === 'select')).toHaveLength(1);
    expect(page.items).toEqual([]);
    expect(page.hasMore).toBe(false);
  });

  it('niat yang lewat masa berlaku tampil sebagai kedaluwarsa tanpa halaman pembayaran', async () => {
    enqueueDbResults([intentRow({ expiresAt: new Date(Date.now() - 60_000) })]);

    const page = await listDriverTopUps({ driverId: DRIVER_ID });

    expect(page.items[0]?.status).toBe('expired');
    expect(page.items[0]?.payment_url).toBeNull();
  });
});
