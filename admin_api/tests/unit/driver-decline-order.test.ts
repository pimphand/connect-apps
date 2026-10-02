import { beforeEach, describe, expect, it, vi } from 'vitest';

import { isAppError } from '@/lib/http/errors';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

vi.mock('@/realtime/publish', () => ({
  publishOrderEvent: vi.fn(async () => undefined),
  clearOrderOfferDeadline: vi.fn(async () => undefined),
}));

const { publishOrderOfferRemovedForDriver } = vi.hoisted(() => ({
  publishOrderOfferRemovedForDriver: vi.fn(async () => undefined),
}));

vi.mock('@/server/request-feed.service', () => ({
  publishOrderOfferAvailable: vi.fn(async () => undefined),
  publishOrderOfferRemoved: vi.fn(async () => undefined),
  publishOrderOfferRemovedForDriver,
  publishRequestAvailable: vi.fn(async () => undefined),
  publishRequestRemoved: vi.fn(async () => undefined),
}));

vi.mock('@/server/driver-greeting.service', () => ({
  sendDriverGreetingMessage: vi.fn(async () => undefined),
}));

vi.mock('@/server/route.service', () => ({
  warmOrderRoute: vi.fn(async () => undefined),
}));

import { enqueueDbResults, resetFakeDb } from './support/fake-db';

import { driverDeclineOrder } from '@/server/order.service';

function driverRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'drv_1',
    name: 'Eko Saputra',
    status: 'active',
    isOnline: true,
    lastLat: -6.9,
    lastLng: 107.6,
    ...overrides,
  };
}

function orderRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'ord_1',
    status: 'searching_driver',
    serviceType: 'ojek',
    driverId: null,
    ...overrides,
  };
}

describe('driverDeclineOrder', () => {
  beforeEach(() => {
    resetFakeDb();
    publishOrderOfferRemovedForDriver.mockClear();
  });

  it('mencatat penolakan tawaran gelombang aktif lalu menghapus kartunya', async () => {
    enqueueDbResults(
      [driverRow()],
      [orderRow()],
      // Pengaturan alokasi tidak terbaca → jatuh ke bawaan (15 dtk, penalti menolak 1,0).
      undefined,
      [{ id: 'off_1' }],
      undefined,
    );

    await driverDeclineOrder({ driverId: 'drv_1', orderId: 'ord_1' });

    expect(publishOrderOfferRemovedForDriver).toHaveBeenCalledWith('ord_1', 'drv_1');
  });

  it('tetap mencatat pengecualian saat tidak ada tawaran aktif (dari daftar)', async () => {
    enqueueDbResults(
      [driverRow()],
      [orderRow()],
      undefined,
      [],
      // Insert penanda `declined` supaya order yang sama tidak ditawari lagi.
      undefined,
    );

    await driverDeclineOrder({ driverId: 'drv_1', orderId: 'ord_1' });

    expect(publishOrderOfferRemovedForDriver).toHaveBeenCalledWith('ord_1', 'drv_1');
  });

  it('menolak akun yang belum aktif sebelum menyentuh order', async () => {
    enqueueDbResults([driverRow({ status: 'pending' })]);

    const error = await driverDeclineOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('DRIVER_NOT_ACTIVE');
    expect(publishOrderOfferRemovedForDriver).not.toHaveBeenCalled();
  });

  it('order yang sudah diambil driver lain tidak bisa ditolak', async () => {
    enqueueDbResults([driverRow()], [orderRow({ status: 'driver_assigned', driverId: 'drv_2' })]);

    const error = await driverDeclineOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_INVALID_STATUS');
    expect(publishOrderOfferRemovedForDriver).not.toHaveBeenCalled();
  });
});
