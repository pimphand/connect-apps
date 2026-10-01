import { beforeEach, describe, expect, it, vi } from 'vitest';

import { isAppError } from '@/lib/http/errors';

// `vi.hoisted` supaya binding ini sudah ada saat factory `vi.mock` (yang diangkat ke atas
// file) dijalankan.
const {
  recordAudit,
  setDriverAvailability,
  recordDriverLocation,
  getOfferRadiusMeters,
  notifyDriverTestPush,
} = vi.hoisted(() => ({
  recordAudit: vi.fn(async () => undefined),
  setDriverAvailability: vi.fn(async () => ({})),
  recordDriverLocation: vi.fn(async () => [] as string[]),
  getOfferRadiusMeters: vi.fn(async () => 10_000),
  notifyDriverTestPush: vi.fn(async () => ({
    configured: true,
    driverCount: 1,
    deviceCount: 1,
    delivered: 1,
  })),
}));

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

vi.mock('@/server/audit.service', () => ({ recordAudit }));
vi.mock('@/server/driver.service', () => ({ recordDriverLocation, setDriverAvailability }));
// Sisanya tidak dipanggil oleh `updateSimulationDriver`; di-mock supaya berkas uji tidak
// menyeret seluruh grafik layanan (chat, dompet, order, rute) ke dalam proses.
vi.mock('@/server/chat.service', () => ({}));
vi.mock('@/server/customer.service', () => ({}));
vi.mock('@/server/driver-wallet.service', () => ({}));
vi.mock('@/server/order.service', () => ({}));
vi.mock('@/server/payment.service', () => ({}));
vi.mock('@/server/route.service', () => ({}));
vi.mock('@/server/settings.service', () => ({ getOfferRadiusMeters }));
vi.mock('@/server/push.service', () => ({ notifyDriverTestPush }));
vi.mock('@/realtime/publish', () => ({ publishOrderEvent: vi.fn(async () => undefined) }));

import { enqueueDbResults, resetFakeDb } from './support/fake-db';

import {
  listEligibleDriversForSimulationOrder,
  sendSimulationTestPush,
  updateSimulationDriver,
} from '@/server/simulation.service';

const BANDUNG = { lat: -6.902481, lng: 107.618813 };
const FAR = { lat: -6.9, lng: 107.9 };

function orderRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'ord_1',
    status: 'searching_driver',
    pickupLat: BANDUNG.lat,
    pickupLng: BANDUNG.lng,
    ...overrides,
  };
}

function driverRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'drv_1',
    name: 'Eko',
    plateNumber: 'D 1234 ABC',
    isOnline: true,
    lastLat: BANDUNG.lat,
    lastLng: BANDUNG.lng,
    lastSeenAt: new Date(),
    ...overrides,
  };
}

function currentDriver(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return { isOnline: false, lastLat: null, lastLng: null, ...overrides };
}

describe('updateSimulationDriver', () => {
  beforeEach(() => {
    resetFakeDb();
    recordAudit.mockClear();
    setDriverAvailability.mockClear();
    recordDriverLocation.mockClear();
  });

  it('mengonlinekan driver tanpa menyentuh posisinya', async () => {
    enqueueDbResults([currentDriver()]);

    const result = await updateSimulationDriver({
      staffId: 'stf_1',
      driverId: 'drv_1',
      isOnline: true,
      ip: '10.0.0.1',
    });

    expect(setDriverAvailability).toHaveBeenCalledWith({ driverId: 'drv_1', isOnline: true });
    expect(recordDriverLocation).not.toHaveBeenCalled();
    expect(result).toEqual({ id: 'drv_1', is_online: true, last_lat: null, last_lng: null });
  });

  it('memindahkan posisi tanpa diam-diam mengubah status online', async () => {
    enqueueDbResults([currentDriver({ isOnline: true, lastLat: 1, lastLng: 2 })]);

    const result = await updateSimulationDriver({
      staffId: 'stf_1',
      driverId: 'drv_1',
      position: { lat: -6.9, lng: 107.6 },
      ip: null,
    });

    expect(recordDriverLocation).toHaveBeenCalledWith({
      driverId: 'drv_1',
      lat: -6.9,
      lng: 107.6,
    });
    expect(setDriverAvailability).not.toHaveBeenCalled();
    expect(result).toEqual({ id: 'drv_1', is_online: true, last_lat: -6.9, last_lng: 107.6 });
  });

  it('mengonlinekan sekaligus memindahkan posisi lewat satu jalur', async () => {
    enqueueDbResults([currentDriver()]);

    await updateSimulationDriver({
      staffId: 'stf_1',
      driverId: 'drv_1',
      isOnline: true,
      position: { lat: -6.8, lng: 107.5 },
      ip: null,
    });

    expect(setDriverAvailability).toHaveBeenCalledWith({
      driverId: 'drv_1',
      isOnline: true,
      lat: -6.8,
      lng: 107.5,
    });
  });

  it('mencatat audit nilai sebelum → sesudah', async () => {
    enqueueDbResults([currentDriver({ lastLat: 1, lastLng: 2 })]);

    await updateSimulationDriver({
      staffId: 'stf_9',
      driverId: 'drv_1',
      isOnline: true,
      ip: '10.0.0.9',
    });

    expect(recordAudit).toHaveBeenCalledWith(
      expect.objectContaining({
        staffUserId: 'stf_9',
        action: 'driver.simulate_state',
        entityType: 'driver',
        entityId: 'drv_1',
        before: { is_online: false, last_lat: 1, last_lng: 2 },
        after: { is_online: true, last_lat: 1, last_lng: 2 },
        ip: '10.0.0.9',
      }),
    );
  });

  it('menolak driver yang tidak ada tanpa menyentuh jalur driver', async () => {
    enqueueDbResults([]);

    const error = await updateSimulationDriver({
      staffId: 'stf_1',
      driverId: 'drv_hilang',
      isOnline: true,
      ip: null,
    }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('NOT_FOUND');
    expect(setDriverAvailability).not.toHaveBeenCalled();
  });
});

/**
 * Notifikasi percobaan dari halaman `/simulasi`.
 *
 * Jalur ini ada supaya pertanyaan "kenapa notifikasi tidak muncul" bisa dijawab dari server:
 * balasannya memisahkan "belum dikonfigurasi", "tidak ada perangkat", dan "gagal terkirim" —
 * tiga sebab yang tidak bisa dibedakan dari sisi aplikasi.
 */
describe('sendSimulationTestPush', () => {
  beforeEach(() => {
    resetFakeDb();
    recordAudit.mockClear();
    notifyDriverTestPush.mockClear();
    notifyDriverTestPush.mockResolvedValue({
      configured: true,
      driverCount: 1,
      deviceCount: 1,
      delivered: 1,
    });
  });

  it('meneruskan hasil pengiriman ke pemanggil dalam bentuk snake_case', async () => {
    enqueueDbResults([{ id: 'drv_1' }]);

    const result = await sendSimulationTestPush({
      staffId: 'stf_1',
      driverId: 'drv_1',
      ip: '10.0.0.1',
    });

    expect(notifyDriverTestPush).toHaveBeenCalledWith({ driverId: 'drv_1' });
    expect(result).toEqual({ configured: true, device_count: 1, delivered: 1 });
  });

  it('tetap mencatat audit saat belum dikonfigurasi', async () => {
    enqueueDbResults([{ id: 'drv_1' }]);
    notifyDriverTestPush.mockResolvedValue({
      configured: false,
      driverCount: 1,
      deviceCount: 0,
      delivered: 0,
    });

    const result = await sendSimulationTestPush({ staffId: 'stf_9', driverId: 'drv_1', ip: null });

    expect(result).toEqual({ configured: false, device_count: 0, delivered: 0 });
    expect(recordAudit).toHaveBeenCalledWith(
      expect.objectContaining({
        staffUserId: 'stf_9',
        action: 'driver.push_test',
        entityType: 'driver',
        entityId: 'drv_1',
        after: { configured: false, device_count: 0, delivered: 0 },
      }),
    );
  });

  it('menolak driver yang tidak ada tanpa mengirim notifikasi', async () => {
    enqueueDbResults([]);

    const error = await sendSimulationTestPush({
      staffId: 'stf_1',
      driverId: 'drv_hilang',
      ip: null,
    }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('NOT_FOUND');
    expect(notifyDriverTestPush).not.toHaveBeenCalled();
  });
});

describe('listEligibleDriversForSimulationOrder', () => {
  beforeEach(() => {
    resetFakeDb();
    getOfferRadiusMeters.mockReset();
    getOfferRadiusMeters.mockResolvedValue(10_000);
  });

  it('menandai driver di dalam radius sebagai layak, beserta jaraknya', async () => {
    enqueueDbResults([orderRow()], [driverRow()]);

    const result = await listEligibleDriversForSimulationOrder('ord_1');

    expect(result.radius_meters).toBe(10_000);
    expect(result.drivers).toEqual([
      expect.objectContaining({ driver_id: 'drv_1', eligible: true, reason: 'ok' }),
    ]);
    expect(result.drivers[0]?.distance_meters).toBeLessThan(10_000);
  });

  it('menolak driver di luar radius dengan alasan out_of_range', async () => {
    enqueueDbResults([orderRow()], [driverRow({ lastLat: FAR.lat, lastLng: FAR.lng })]);

    const result = await listEligibleDriversForSimulationOrder('ord_1');

    expect(result.drivers[0]).toMatchObject({ eligible: false, reason: 'out_of_range' });
    expect(result.drivers[0]?.distance_meters).toBeGreaterThan(10_000);
  });

  it('menolak posisi basi dan posisi yang belum ada dengan alasan berbeda', async () => {
    enqueueDbResults(
      [orderRow()],
      [
        driverRow({ id: 'drv_stale', lastSeenAt: new Date(Date.now() - 10 * 60 * 1000) }),
        driverRow({ id: 'drv_null', lastLat: null, lastLng: null, lastSeenAt: null }),
      ],
    );

    const result = await listEligibleDriversForSimulationOrder('ord_1');
    const byId = new Map(result.drivers.map((entry) => [entry.driver_id, entry]));

    expect(byId.get('drv_stale')).toMatchObject({ eligible: false, reason: 'position_stale' });
    expect(byId.get('drv_null')).toMatchObject({
      eligible: false,
      reason: 'position_unknown',
      distance_meters: null,
    });
  });

  it('mengurutkan yang layak lebih dulu, lalu yang terdekat', async () => {
    enqueueDbResults(
      [orderRow()],
      [
        driverRow({ id: 'drv_jauh', lastLat: FAR.lat, lastLng: FAR.lng }),
        driverRow({ id: 'drv_dekat', lastLat: BANDUNG.lat, lastLng: BANDUNG.lng }),
      ],
    );

    const result = await listEligibleDriversForSimulationOrder('ord_1');

    expect(result.drivers.map((entry) => entry.driver_id)).toEqual(['drv_dekat', 'drv_jauh']);
    expect(result.drivers[0]?.eligible).toBe(true);
  });
});
