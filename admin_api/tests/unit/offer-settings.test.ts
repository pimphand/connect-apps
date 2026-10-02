import { beforeEach, describe, expect, it, vi } from 'vitest';

// `vi.hoisted` supaya binding ini sudah ada saat factory `vi.mock` (yang diangkat ke atas
// file) dijalankan.
const { recordAudit } = vi.hoisted(() => ({ recordAudit: vi.fn(async () => undefined) }));

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

vi.mock('@/server/audit.service', () => ({ recordAudit }));

import { enqueueDbResults, resetFakeDb } from './support/fake-db';

import {
  getOfferRadiusMeters,
  getOfferWindowSeconds,
  setOfferRadiusMeters,
  setOfferWindowSeconds,
} from '@/server/settings.service';
import { DRIVER_OFFER_RADIUS_METERS } from '@/types/orders';

describe('getOfferRadiusMeters', () => {
  beforeEach(() => {
    resetFakeDb();
    recordAudit.mockClear();
  });

  it('membaca nilai dari pengaturan', async () => {
    enqueueDbResults([{ radiusMeters: 7_000 }]);

    expect(await getOfferRadiusMeters()).toBe(7_000);
  });

  it('jatuh ke konstanta bawaan saat pengaturan tidak terbaca', async () => {
    // Tanpa hasil: barisan query melempar saat destructuring, dan itu harus ditelan.
    expect(await getOfferRadiusMeters()).toBe(DRIVER_OFFER_RADIUS_METERS);
  });
});

describe('getOfferWindowSeconds', () => {
  beforeEach(() => {
    resetFakeDb();
    recordAudit.mockClear();
  });

  it('membaca nilai dari pengaturan', async () => {
    enqueueDbResults([{ windowSeconds: 30 }]);

    expect(await getOfferWindowSeconds()).toBe(30);
  });

  it('jatuh ke bawaan saat pengaturan tidak terbaca', async () => {
    // Tanpa hasil: barisan query melempar saat destructuring, dan itu harus ditelan.
    expect(await getOfferWindowSeconds()).toBe(15);
  });
});

describe('setOfferWindowSeconds', () => {
  beforeEach(() => {
    resetFakeDb();
    recordAudit.mockClear();
  });

  it('menolak nilai di luar batas sebelum menyentuh basis data', async () => {
    const error = await setOfferWindowSeconds({ seconds: 4, actorId: 'stf_1' }).catch((e) => e);

    expect(error).toMatchObject({ code: 'OFFER_WINDOW_INVALID', status: 422 });
    expect(recordAudit).not.toHaveBeenCalled();
  });

  it('menyimpan nilai dan mencatat audit nilai lama → baru', async () => {
    enqueueDbResults([{ radiusMeters: 5_000, windowSeconds: 15 }], [{ windowSeconds: 30 }]);

    const result = await setOfferWindowSeconds({ seconds: 30, actorId: 'stf_1', ip: '10.0.0.1' });

    expect(result).toEqual({ before: 15, after: 30 });
    expect(recordAudit).toHaveBeenCalledWith(
      expect.objectContaining({
        staffUserId: 'stf_1',
        action: 'settings.update',
        entityType: 'offer_settings',
        entityId: 'default',
        before: { window_seconds: 15 },
        after: { window_seconds: 30 },
        ip: '10.0.0.1',
      }),
    );
  });
});

describe('setOfferRadiusMeters', () => {
  beforeEach(() => {
    resetFakeDb();
    recordAudit.mockClear();
  });

  it('menolak nilai di luar batas sebelum menyentuh basis data', async () => {
    const error = await setOfferRadiusMeters({ meters: 500, actorId: 'stf_1' }).catch((e) => e);

    expect(error).toMatchObject({ code: 'OFFER_RADIUS_INVALID', status: 422 });
    expect(recordAudit).not.toHaveBeenCalled();
  });

  it('menyimpan nilai dan mencatat audit nilai lama → baru', async () => {
    enqueueDbResults([{ radiusMeters: 5_000 }], [{ radiusMeters: 8_000 }]);

    const result = await setOfferRadiusMeters({ meters: 8_000, actorId: 'stf_1', ip: '10.0.0.1' });

    expect(result).toEqual({ before: 5_000, after: 8_000 });
    expect(recordAudit).toHaveBeenCalledWith(
      expect.objectContaining({
        staffUserId: 'stf_1',
        action: 'settings.update',
        entityType: 'offer_settings',
        entityId: 'default',
        before: { radius_meters: 5_000 },
        after: { radius_meters: 8_000 },
        ip: '10.0.0.1',
      }),
    );
  });
});
