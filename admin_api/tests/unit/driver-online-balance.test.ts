import { beforeEach, describe, expect, it, vi } from 'vitest';

import { isAppError } from '@/lib/http/errors';
import { DRIVER_MIN_BALANCE_TO_ONLINE } from '@/types/driver-money';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

const publishDriverOffersEvent = vi.hoisted(() => vi.fn(async () => undefined));

vi.mock('@/realtime/publish', () => ({
  publishOrderEvent: vi.fn(async () => undefined),
  publishDriverOffersEvent,
}));

vi.mock('@/server/audit.service', () => ({ recordAudit: vi.fn(async () => undefined) }));

import { enqueueDbResults, resetFakeDb } from './support/fake-db';

import {
  forceOfflineWhenBalanceBelowMinimum,
  setDriverAvailability,
} from '@/server/driver.service';

function driverRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'drv_1',
    name: 'Eko Saputra',
    phone: '081298765401',
    status: 'active',
    isOnline: false,
    vehicleType: 'motor',
    plateNumber: 'D 1234 ABC',
    photoKey: null,
    lastLat: null,
    lastLng: null,
    lastSeenAt: null,
    createdAt: new Date('2026-09-01T00:00:00.000Z'),
    deletedAt: null,
    ...overrides,
  };
}

function walletRow(balance: number): Record<string, unknown> {
  return { id: 'wal_1', driverId: 'drv_1', balance };
}

/**
 * Aturan "saldo minimum untuk Online" — satu tempat yang menjaga agar driver tidak menerima
 * order tunai yang biaya layanannya tidak sanggup ia tanggung di akhir perjalanan.
 *
 * Diuji lewat `db` tiruan: yang diperiksa adalah urutan dan bentuk keputusannya (menolak,
 * mengubah status, memberi tahu lewat kanal), bukan SQL-nya.
 */
describe('setDriverAvailability — syarat saldo untuk Online', () => {
  beforeEach(() => {
    resetFakeDb();
    publishDriverOffersEvent.mockClear();
  });

  it('menolak menyala saat saldo di bawah batas', async () => {
    enqueueDbResults([driverRow()], [walletRow(DRIVER_MIN_BALANCE_TO_ONLINE - 1)]);

    const error = await setDriverAvailability({ driverId: 'drv_1', isOnline: true }).catch((e) => e);

    expect(isAppError(error)).toBe(true);
    if (!isAppError(error)) throw new Error('seharusnya AppError');
    expect(error.code).toBe('DRIVER_BALANCE_TOO_LOW');
    expect(error.status).toBe(422);
    expect(error.details).toMatchObject({
      balance: DRIVER_MIN_BALANCE_TO_ONLINE - 1,
      required: DRIVER_MIN_BALANCE_TO_ONLINE,
    });
    // Pesannya menyebut angkanya: driver perlu tahu berapa yang harus ia isi.
    expect(error.message).toContain('10.000');
  });

  it('mengizinkan menyala tepat di batas saldo', async () => {
    enqueueDbResults(
      [driverRow()],
      [walletRow(DRIVER_MIN_BALANCE_TO_ONLINE)],
      [driverRow({ isOnline: true, lastSeenAt: new Date() })],
    );

    const dto = await setDriverAvailability({ driverId: 'drv_1', isOnline: true });

    expect(dto.is_online).toBe(true);
  });

  it('tidak memeriksa saldo saat mematikan Online', async () => {
    // Tanpa hasil dompet di antrean: kalau fungsinya membaca saldo, query kedua akan kosong
    // dan pembacaan berikutnya bergeser — perubahan status ini harus lolos apa adanya.
    enqueueDbResults([driverRow({ isOnline: true })], [driverRow({ isOnline: false })]);

    const dto = await setDriverAvailability({ driverId: 'drv_1', isOnline: false });

    expect(dto.is_online).toBe(false);
  });
});

describe('forceOfflineWhenBalanceBelowMinimum', () => {
  beforeEach(() => {
    resetFakeDb();
    publishDriverOffersEvent.mockClear();
  });

  it('mematikan driver dan memberi tahu kanal tawarannya saat saldo habis', async () => {
    enqueueDbResults([walletRow(0)], [{ id: 'drv_1' }]);

    const changed = await forceOfflineWhenBalanceBelowMinimum('drv_1');

    expect(changed).toBe(true);
    expect(publishDriverOffersEvent).toHaveBeenCalledWith(
      'drv_1',
      expect.objectContaining({
        type: 'driver.offline',
        reason: 'BALANCE_BELOW_MINIMUM',
        balance: 0,
        min_balance: DRIVER_MIN_BALANCE_TO_ONLINE,
      }),
    );
  });

  it('tidak menyentuh apa pun saat saldonya masih cukup', async () => {
    enqueueDbResults([walletRow(DRIVER_MIN_BALANCE_TO_ONLINE)]);

    const changed = await forceOfflineWhenBalanceBelowMinimum('drv_1');

    expect(changed).toBe(false);
    expect(publishDriverOffersEvent).not.toHaveBeenCalled();
  });

  it('diam saja kalau driver ternyata sudah Offline (tidak ada perubahan, tidak ada event)', async () => {
    // Update bersyarat `is_online = true` tidak mengembalikan baris apa pun.
    enqueueDbResults([walletRow(0)], []);

    const changed = await forceOfflineWhenBalanceBelowMinimum('drv_1');

    expect(changed).toBe(false);
    expect(publishDriverOffersEvent).not.toHaveBeenCalled();
  });
});
