import { beforeEach, describe, expect, it, vi } from 'vitest';

import { isAppError } from '@/lib/http/errors';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import { getDriverRatingSummary, getRatingsForOrderIds, rateOrder } from '@/server/rating.service';

function orderRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'ord_1',
    customerId: 'cus_1',
    driverId: 'drv_1',
    status: 'completed',
    ...overrides,
  };
}

function ratingRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'rat_1',
    orderId: 'ord_1',
    driverId: 'drv_1',
    customerId: 'cus_1',
    stars: 5,
    comment: 'Ramah dan bersih',
    createdAt: new Date('2026-10-01T07:05:00.000Z'),
    ...overrides,
  };
}

/** Jalur sukses: baca order → cek penilaian lama → insert → baca penilaian → ringkasan driver. */
function enqueueSuccess(): void {
  enqueueDbResults([orderRow()], [], [{ id: 'rat_1' }], [ratingRow()], [{ total: 1, average: 5 }]);
}

describe('rateOrder', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menyimpan penilaian dan mengembalikan rating + ringkasan driver', async () => {
    enqueueSuccess();

    const result = await rateOrder({
      userId: 'cus_1',
      orderId: 'ord_1',
      stars: 5,
      comment: 'Ramah dan bersih',
    });

    expect(result.rating).toEqual({
      order_id: 'ord_1',
      stars: 5,
      comment: 'Ramah dan bersih',
      created_at: '2026-10-01T07:05:00.000Z',
    });
    expect(result.driver).toEqual({ rating: 5, rating_count: 1 });
    // Benar-benar menulis baris, bukan sekadar membalas sukses.
    expect(fakeDbQueries().some((query) => query.op === 'insert')).toBe(true);
  });

  it('menolak skala di luar 1–5 atau bukan bilangan bulat tanpa menyentuh database', async () => {
    for (const stars of [0, 6, 3.5, -1]) {
      resetFakeDb();

      const error = await rateOrder({ userId: 'cus_1', orderId: 'ord_1', stars }).catch((e) => e);

      expect(isAppError(error)).toBe(true);
      if (!isAppError(error)) throw new Error('seharusnya AppError');
      expect(error.code).toBe('VALIDATION_ERROR');
      expect(fakeDbQueries()).toHaveLength(0);
    }
  });

  it('menolak order milik orang lain seperti order yang tidak ada', async () => {
    enqueueDbResults([orderRow({ customerId: 'cus_lain' })]);

    const error = await rateOrder({ userId: 'cus_1', orderId: 'ord_1', stars: 5 }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('NOT_FOUND');
  });

  it('menolak order yang belum selesai', async () => {
    enqueueDbResults([orderRow({ status: 'trip_started' })]);

    const error = await rateOrder({ userId: 'cus_1', orderId: 'ord_1', stars: 5 }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_NOT_COMPLETED');
  });

  it('menolak order completed yang datanya tidak punya driver', async () => {
    enqueueDbResults([orderRow({ driverId: null })]);

    const error = await rateOrder({ userId: 'cus_1', orderId: 'ord_1', stars: 5 }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_DRIVER_MISSING');
  });

  it('menolak penilaian kedua dan membawa penilaian yang sudah ada', async () => {
    enqueueDbResults([orderRow()], [ratingRow({ stars: 4 })]);

    const error = await rateOrder({ userId: 'cus_1', orderId: 'ord_1', stars: 5 }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_ALREADY_RATED');
    expect(error.status).toBe(409);
    expect(error.details).toMatchObject({ rating: { stars: 4 } });
  });
});

describe('getDriverRatingSummary', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('mengembalikan null saat belum ada penilaian', async () => {
    enqueueDbResults([]);

    expect(await getDriverRatingSummary('drv_1')).toEqual({ rating: null, rating_count: 0 });
  });

  it('membulatkan rata-rata ke dua desimal', async () => {
    enqueueDbResults([{ total: 3, average: 4.6666667 }]);

    expect(await getDriverRatingSummary('drv_1')).toEqual({ rating: 4.67, rating_count: 3 });
  });
});

describe('getRatingsForOrderIds', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('tidak menjalankan query untuk daftar kosong', async () => {
    const map = await getRatingsForOrderIds([]);

    expect(map.size).toBe(0);
    expect(fakeDbQueries()).toHaveLength(0);
  });
});
