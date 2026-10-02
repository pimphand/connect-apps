import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

vi.mock('@/realtime/publish', () => ({
  publishOrderEvent: vi.fn(async () => undefined),
  publishDriverOffersEvent: vi.fn(async () => undefined),
}));

const recordAudit = vi.hoisted(() => vi.fn(async () => undefined));

vi.mock('@/server/audit.service', () => ({ recordAudit }));

// Penyimpanan objeknya tidak diuji di sini — yang diuji adalah urutan keputusan di sekitarnya
// (baris foto dipindah, objek lama dibuang, jejaknya tercatat). Sisanya dibiarkan asli supaya
// `driverPhotoUrl` di `toDriverDTO` tetap memakai aturan sebenarnya.
vi.mock('@/server/driver-asset.service', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@/server/driver-asset.service')>();

  return {
    ...actual,
    storeDriverPhoto: vi.fn(async () => ({ key: 'driver/drv_1/photo/baru.webp' })),
    discardDriverAsset: vi.fn(async () => undefined),
  };
});

import { enqueueDbResults, fakeDbQueries, resetFakeDb } from './support/fake-db';

import { removeDriverPhotoByStaff, setDriverPhotoByStaff } from '@/server/driver.service';

const STAFF = { id: 'stf_1' };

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

/**
 * Foto profil driver diatur staf, bukan pemiliknya.
 *
 * Yang paling penting di sini bukan gambarnya tersimpan, melainkan bahwa **perubahan itu
 * tercatat** — inilah satu-satunya cara penumpang bisa mencocokkan driver yang datang dengan
 * yang terdaftar, jadi siapa yang menggantinya harus bisa ditelusuri dari audit log.
 *
 * Urutan query di antrean: baca driver → baca driver (di `updateDriverPhoto`/`removeDriverPhoto`)
 * → tulis baris foto → baca driver (untuk balasan detail) → dokumen → statistik order →
 * jumlah perangkat notifikasi → penilaian driver.
 */
function enqueueStaffPhotoSuccess(photoKey: string | null): void {
  enqueueDbResults(
    [driverRow()],
    [driverRow()],
    [driverRow({ photoKey })],
    [driverRow({ photoKey })],
    [],
    [{ completed: 0, cancelled: 0 }],
    [{ count: 0 }],
    [],
  );
}

describe('foto profil driver diatur staf', () => {
  beforeEach(() => {
    resetFakeDb();
    recordAudit.mockClear();
  });

  it('mengunggah foto atas nama staf dan mencatatnya di audit', async () => {
    enqueueStaffPhotoSuccess('driver/drv_1/photo/baru.webp');

    const detail = await setDriverPhotoByStaff({
      staff: STAFF,
      driverId: 'drv_1',
      bytes: new Uint8Array([1, 2, 3]),
      ip: '127.0.0.1',
    });

    expect(detail.id).toBe('drv_1');
    // Ikut dibawa di detail driver: nol berarti server tidak punya tujuan notifikasi.
    expect(detail.registered_devices).toBe(0);

    // Persis satu catatan: aksi staf tidak boleh tercatat dua kali.
    expect(recordAudit).toHaveBeenCalledTimes(1);
    expect(recordAudit).toHaveBeenCalledWith(
      expect.objectContaining({
        staffUserId: 'stf_1',
        action: 'driver.update_photo',
        entityType: 'driver',
        entityId: 'drv_1',
        // Yang dicatat adalah *ada/tidaknya* foto, bukan kunci objeknya di bucket.
        before: { has_photo: false },
        after: { has_photo: true },
        ip: '127.0.0.1',
      }),
    );

    // Baris foto memang ditulis, bukan hanya dicatat di audit.
    expect(fakeDbQueries().some((query) => query.op === 'update')).toBe(true);
  });

  it('menghapus foto atas nama staf dan mencatatnya juga', async () => {
    enqueueDbResults(
      [driverRow({ photoKey: 'driver/drv_1/photo/lama.webp' })],
      [driverRow({ photoKey: 'driver/drv_1/photo/lama.webp' })],
      [driverRow({ photoKey: null })],
      [driverRow({ photoKey: null })],
      [],
      [{ completed: 0, cancelled: 0 }],
      [{ count: 0 }],
      [],
    );

    const detail = await removeDriverPhotoByStaff({ staff: STAFF, driverId: 'drv_1', ip: null });

    expect(detail.id).toBe('drv_1');
    expect(recordAudit).toHaveBeenCalledTimes(1);
    expect(recordAudit).toHaveBeenCalledWith(
      expect.objectContaining({
        action: 'driver.remove_photo',
        before: { has_photo: true },
        after: { has_photo: false },
        ip: null,
      }),
    );
  });
});
