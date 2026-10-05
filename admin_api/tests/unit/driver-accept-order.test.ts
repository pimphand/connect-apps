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

vi.mock('@/server/request-feed.service', () => ({
  publishOrderOfferAvailable: vi.fn(async () => undefined),
  publishOrderOfferRemoved: vi.fn(async () => undefined),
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

import { driverAcceptOrder } from '@/server/order.service';

const BANDUNG = { lat: -6.902481, lng: 107.618813 };
const DAGO = { lat: -6.885028, lng: 107.613608 };
const FAR = { lat: -6.9, lng: 107.9 };

function driverRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'drv_1',
    name: 'Eko Saputra',
    phone: '081298765401',
    status: 'active',
    isOnline: true,
    vehicleType: 'motor',
    lastLat: BANDUNG.lat,
    lastLng: BANDUNG.lng,
    lastSeenAt: new Date(),
    ...overrides,
  };
}

function orderRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'ord_1',
    code: 'ORD-1',
    status: 'searching_driver',
    serviceType: 'ojek',
    customerId: 'cus_1',
    driverId: null,
    pickupAddress: 'Jl. Dago',
    pickupLat: DAGO.lat,
    pickupLng: DAGO.lng,
    dropAddress: 'Jl. Braga',
    dropLat: -6.91,
    dropLng: 107.6,
    distanceMeters: 4200,
    fare: 15000,
    discount: 0,
    total: 15000,
    paymentMethod: 'cash',
    voucherId: null,
    cancelReason: null,
    cancelledBy: null,
    cancelledAt: null,
    createdAt: new Date('2026-10-01T09:00:00.000Z'),
    updatedAt: new Date('2026-10-01T09:00:00.000Z'),
    ...overrides,
  };
}

function joinedRow(): Record<string, unknown> {
  return {
    order: orderRow({ status: 'driver_assigned', driverId: 'drv_1' }),
    customer: { id: 'cus_1', name: 'Budi', phone: '081200000000' },
    driver: null,
    voucherCode: null,
  };
}

/**
 * Urutan query pada jalur sukses:
 * driver → order → pengaturan radius → update order → insert event →
 * pencatatan tawaran (pengaturan alokasi + 3 update) → detail → timeline → notes →
 * penilaian order → penilaian driver.
 */
function enqueueAcceptSuccess(options: { radiusMeters?: number } = {}): void {
  enqueueDbResults(
    [driverRow()],
    [orderRow()],
    [{ radiusMeters: options.radiusMeters ?? 5_000 }],
    [{ id: 'ord_1' }],
    undefined,
    // recordOfferAccepted: pengaturan alokasi, lalu update order_offers (accepted),
    // update order_offers (superseded), dan update skor driver.
    undefined,
    undefined,
    undefined,
    undefined,
    [joinedRow()],
    [],
    [],
    [],
    [],
  );
}

describe('driverAcceptOrder — penegakan radius', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menerima order yang berada di dalam radius', async () => {
    enqueueAcceptSuccess();

    const detail = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' });

    expect(detail.id).toBe('ord_1');
    expect(detail.status).toBe('driver_assigned');
  });

  it('menolak order di luar radius dengan ORDER_OUT_OF_RANGE', async () => {
    enqueueDbResults(
      [driverRow({ lastLat: FAR.lat, lastLng: FAR.lng })],
      [orderRow()],
      [{ radiusMeters: 5_000 }],
    );

    const error = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_OUT_OF_RANGE');
    expect(error.details).toMatchObject({ max_distance_meters: 5_000 });
    expect(error.details?.distance_meters).toBeGreaterThan(5_000);
  });

  it('menghormati radius dari pengaturan, bukan konstanta', async () => {
    // Jarak Bandung → Dago ≈ 2 km. Dengan pengaturan 1 km, order yang tadinya sah jadi ditolak.
    enqueueDbResults(
      [driverRow()],
      [orderRow()],
      [{ radiusMeters: 1_000 }],
    );

    const error = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_OUT_OF_RANGE');
    expect(error.details).toMatchObject({ max_distance_meters: 1_000 });
  });

  it('menolak driver yang posisinya belum diketahui', async () => {
    enqueueDbResults(
      [driverRow({ lastLat: null, lastLng: null, lastSeenAt: null })],
      [orderRow()],
      [{ radiusMeters: 5_000 }],
    );

    const error = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('DRIVER_POSITION_UNKNOWN');
  });

  it('menolak driver yang posisinya sudah basi', async () => {
    enqueueDbResults(
      [driverRow({ lastSeenAt: new Date(Date.now() - 10 * 60 * 1000) })],
      [orderRow()],
      [{ radiusMeters: 5_000 }],
    );

    const error = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('DRIVER_POSITION_STALE');
  });

  it('menolak driver yang belum aktif sebelum menyentuh order', async () => {
    enqueueDbResults([driverRow({ status: 'pending' })]);

    const error = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('DRIVER_NOT_ACTIVE');
  });

  it('tetap menolak order yang sudah diambil driver lain', async () => {
    enqueueDbResults([driverRow()], [orderRow({ driverId: 'drv_2' })]);

    const error = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_TAKEN');
  });
});

describe('driverAcceptOrder — pencocokan kendaraan', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menolak driver motor yang mencoba mengambil order mobil', async () => {
    enqueueDbResults(
      [driverRow({ vehicleType: 'motor' })],
      [orderRow({ serviceType: 'car' })],
    );

    const error = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('ORDER_VEHICLE_MISMATCH');
    expect(error.details).toMatchObject({ vehicle_type: 'motor', service_type: 'car' });
  });

  it('menerima order mobil untuk driver mobil', async () => {
    const joined = joinedRow();
    (joined.order as Record<string, unknown>).serviceType = 'car';

    enqueueDbResults(
      [driverRow({ vehicleType: 'car' })],
      [orderRow({ serviceType: 'car' })],
      [{ radiusMeters: 5_000 }],
      [{ id: 'ord_1' }],
      undefined,
      undefined,
      undefined,
      undefined,
      undefined,
      [joined],
      [],
      [],
      [],
      [],
    );

    const detail = await driverAcceptOrder({ driverId: 'drv_1', orderId: 'ord_1' });

    expect(detail.status).toBe('driver_assigned');
  });
});
