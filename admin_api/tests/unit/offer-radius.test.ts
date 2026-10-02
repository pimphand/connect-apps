import { describe, expect, it } from 'vitest';

import { distanceMeters } from '@/lib/geo';
import {
  DRIVER_POSITION_MAX_AGE_MS,
  checkOfferRadius,
  isWithinOfferRadius,
  resolveOfferPosition,
} from '@/lib/offer-radius';
import { DRIVER_OFFER_RADIUS_METERS } from '@/types/orders';

const NOW = new Date('2026-10-01T10:00:00.000Z');
const BANDUNG = { lat: -6.902481, lng: 107.618813 };
const DAGO = { lat: -6.885028, lng: 107.613608 };
// Sekitar 2 km dari BANDUNG — jauh di dalam radius bawaan.
const DAGO_DISTANCE = distanceMeters(BANDUNG, DAGO);

describe('isWithinOfferRadius', () => {
  it('menolak jarak yang tidak diketahui', () => {
    expect(isWithinOfferRadius(null)).toBe(false);
  });

  it('menerima jarak yang sama dengan atau di bawah radius', () => {
    expect(isWithinOfferRadius(1_000)).toBe(true);
    expect(isWithinOfferRadius(DRIVER_OFFER_RADIUS_METERS)).toBe(true);
  });

  it('menolak jarak di atas radius', () => {
    expect(isWithinOfferRadius(DRIVER_OFFER_RADIUS_METERS + 1)).toBe(false);
  });

  it('menghormati radius khusus', () => {
    expect(isWithinOfferRadius(3_000, 2_000)).toBe(false);
    expect(isWithinOfferRadius(3_000, 3_000)).toBe(true);
  });
});

describe('checkOfferRadius', () => {
  it('meloloskan driver yang berada di dalam radius', () => {
    const result = checkOfferRadius({
      position: { lat: BANDUNG.lat, lng: BANDUNG.lng, lastSeenAt: NOW },
      pickup: DAGO,
      now: NOW,
    });

    expect(result.ok).toBe(true);
    if (!result.ok) throw new Error('tidak boleh gagal');
    expect(result.distanceMeters).toBe(DAGO_DISTANCE);
    expect(result.distanceMeters).toBeLessThan(DRIVER_OFFER_RADIUS_METERS);
  });

  it('menolak driver yang di luar radius dan membawa jaraknya', () => {
    const result = checkOfferRadius({
      position: { lat: BANDUNG.lat, lng: BANDUNG.lng, lastSeenAt: NOW },
      pickup: DAGO,
      now: NOW,
      radiusMeters: 500,
    });

    expect(result).toEqual({ ok: false, reason: 'out_of_range', distanceMeters: DAGO_DISTANCE });
  });

  it('menerima jarak tepat di batas radius', () => {
    const result = checkOfferRadius({
      position: { lat: BANDUNG.lat, lng: BANDUNG.lng, lastSeenAt: NOW },
      pickup: DAGO,
      now: NOW,
      radiusMeters: DAGO_DISTANCE,
    });

    expect(result.ok).toBe(true);
  });

  it('menolak posisi yang belum diketahui tanpa menghitung jarak', () => {
    const result = checkOfferRadius({
      position: { lat: null, lng: null, lastSeenAt: NOW },
      pickup: DAGO,
      now: NOW,
    });

    expect(result).toEqual({ ok: false, reason: 'position_unknown', distanceMeters: null });
  });

  it('menolak posisi yang belum pernah dikirim sama sekali', () => {
    const result = checkOfferRadius({
      position: { lat: null, lng: null, lastSeenAt: null },
      pickup: DAGO,
      now: NOW,
    });

    expect(result.ok).toBe(false);
    if (result.ok) throw new Error('tidak boleh lolos');
    expect(result.reason).toBe('position_unknown');
  });

  it('menolak posisi yang sudah basi walau jaraknya dekat', () => {
    const stale = new Date(NOW.getTime() - DRIVER_POSITION_MAX_AGE_MS - 1);
    const result = checkOfferRadius({
      position: { lat: BANDUNG.lat, lng: BANDUNG.lng, lastSeenAt: stale },
      pickup: DAGO,
      now: NOW,
    });

    expect(result).toEqual({ ok: false, reason: 'position_stale', distanceMeters: DAGO_DISTANCE });
  });

  it('menerima posisi yang tepat di batas umur', () => {
    const boundary = new Date(NOW.getTime() - DRIVER_POSITION_MAX_AGE_MS);
    const result = checkOfferRadius({
      position: { lat: BANDUNG.lat, lng: BANDUNG.lng, lastSeenAt: boundary },
      pickup: DAGO,
      now: NOW,
    });

    expect(result.ok).toBe(true);
  });

  it('memakai ambang umur khusus bila diberikan', () => {
    const recent = new Date(NOW.getTime() - 1_000);
    const result = checkOfferRadius({
      position: { lat: BANDUNG.lat, lng: BANDUNG.lng, lastSeenAt: recent },
      pickup: DAGO,
      now: NOW,
      maxAgeMs: 500,
    });

    expect(result.ok).toBe(false);
    if (result.ok) throw new Error('tidak boleh lolos');
    expect(result.reason).toBe('position_stale');
  });

  it('memakai radius bawaan saat radius tidak diberikan', () => {
    // Sekitar 30 km dari Bandung — harus ditolak oleh radius bawaan.
    const farAway = { lat: -6.9, lng: 107.9 };
    const result = checkOfferRadius({
      position: { lat: BANDUNG.lat, lng: BANDUNG.lng, lastSeenAt: NOW },
      pickup: farAway,
      now: NOW,
    });

    expect(result.ok).toBe(false);
    if (result.ok) throw new Error('tidak boleh lolos');
    expect(result.reason).toBe('out_of_range');
  });
});

describe('resolveOfferPosition', () => {
  it('jatuh ke posisi tersimpan saat klien tidak mengirim koordinat', () => {
    // Inilah regresi "driver terdekat tidak menerima order": snapshot tidak membawa koordinat,
    // dan tanpa cadangan ini jaraknya `null` (dianggap di luar radius) sehingga daftarnya kosong.
    expect(resolveOfferPosition({}, { lat: -6.9, lng: 107.6 })).toEqual({ lat: -6.9, lng: 107.6 });
  });

  it('mendahulukan koordinat kiriman klien bila ada', () => {
    expect(resolveOfferPosition({ lat: -6.8, lng: 107.5 }, { lat: -6.9, lng: 107.6 })).toEqual({
      lat: -6.8,
      lng: 107.5,
    });
  });

  it('mengembalikan undefined saat keduanya kosong', () => {
    expect(resolveOfferPosition({}, { lat: null, lng: null })).toEqual({
      lat: undefined,
      lng: undefined,
    });
  });
});
