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

import { isAppError } from '@/lib/http/errors';

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import { createDriverTopUp, getActiveDriverTopUp } from '@/server/driver-topup.service';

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
 * Satu tagihan berjalan per driver.
 *
 * Sama dengan sisi penumpang, tetapi jalurnya berbeda (tabel `driver_topup_intents`), jadi
 * aturannya diuji sendiri: tagihan kedua harus ditolak sebelum apa pun dibuat, dan tagihan
 * yang sudah ada harus bisa dibaca ulang oleh layar.
 */
describe('satu tagihan top up berjalan per driver', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menolak tagihan baru selama masih ada yang menunggu', async () => {
    enqueueDbResults([intentRow()]);

    const error = await createDriverTopUp({ driverId: DRIVER_ID, amount: AMOUNT }).catch(
      (thrown: unknown) => thrown,
    );

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('TOPUP_ALREADY_PENDING');
    expect(error.details?.intent).toMatchObject({
      id: INTENT_ID,
      amount: AMOUNT,
      status: 'pending',
    });
    expect(fakeDbQueries().some((query) => query.op === 'insert')).toBe(false);
  });

  it('mengembalikan niat yang menunggu untuk layar yang baru dibuka', async () => {
    enqueueDbResults([intentRow()]);

    const active = await getActiveDriverTopUp(DRIVER_ID);

    expect(active).toMatchObject({ id: INTENT_ID, status: 'pending' });
  });

  it('tidak ada yang menunggu berarti formulir nominal boleh tampil', async () => {
    enqueueDbResults([]);

    expect(await getActiveDriverTopUp(DRIVER_ID)).toBeNull();
  });

  it('niat yang sudah lewat masa berlakunya tidak lagi dianggap menunggu', async () => {
    enqueueDbResults([intentRow({ expiresAt: new Date(Date.now() - 60_000) })]);

    const active = await getActiveDriverTopUp(DRIVER_ID);

    expect(active?.status).toBe('expired');
    expect(active?.payment_url).toBeNull();
  });
});
