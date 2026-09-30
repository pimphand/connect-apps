import { describe, expect, it } from 'vitest';

import { buildOrderRouteSnapshot } from '@/server/route.service';
import type { StoredOrderRoute } from '@/types/routes';

/**
 * Snapshot rute yang dipakai halaman detail order.
 *
 * Yang diuji di sini adalah keputusan yang tidak boleh salah tanpa disadari: leg mana yang
 * ditampilkan untuk sebuah status, geometri mana yang dipakai, dan kapan posisi terakhir
 * driver **tidak** boleh ikut tampil. Ketiganya pernah jadi sumber kebingungan di klien
 * (ikon yang diam di leg pengantaran), jadi kontraknya diuji di server, bukan hanya dilihat
 * di layar.
 */

const PICKUP = { lat: -6.9175, lng: 107.6191 };
const DROP = { lat: -6.9271, lng: 107.633 };
const DRIVER = { lat: -6.92, lng: 107.62 };

function storedRoute(input: { origin: typeof PICKUP; destination: typeof PICKUP; computedAt: string }): StoredOrderRoute {
  return {
    provider: 'osm',
    origin: input.origin,
    destination: input.destination,
    distance_meters: 4_200,
    duration_seconds: 900,
    points: [input.origin, input.destination],
    computed_at: input.computedAt,
  };
}

const PICKUP_ROUTE = storedRoute({
  origin: DRIVER,
  destination: PICKUP,
  computedAt: '2026-09-30T02:00:00.000Z',
});

const DROP_ROUTE = storedRoute({
  origin: PICKUP,
  destination: DROP,
  computedAt: '2026-09-30T02:30:00.000Z',
});

function snapshot(input: {
  status: Parameters<typeof buildOrderRouteSnapshot>[0]['status'];
  pickupRoute?: unknown;
  dropRoute?: unknown;
  driverPosition?: typeof DRIVER | null;
  driverSeenAt?: Date | string | null;
}) {
  return buildOrderRouteSnapshot({
    status: input.status,
    pickup: PICKUP,
    drop: DROP,
    pickupRoute: input.pickupRoute ?? null,
    dropRoute: input.dropRoute ?? null,
    driverPosition: input.driverPosition ?? null,
    driverSeenAt: input.driverSeenAt ?? null,
  });
}

describe('buildOrderRouteSnapshot', () => {
  it('memakai leg penjemputan selama driver menuju titik jemput', () => {
    const result = snapshot({
      status: 'driver_arriving',
      pickupRoute: PICKUP_ROUTE,
      dropRoute: DROP_ROUTE,
      driverPosition: DRIVER,
      driverSeenAt: new Date('2026-09-30T02:05:00.000Z'),
    });

    expect(result.leg).toBe('pickup');
    expect(result.label).toBe('Menuju titik jemput');
    expect(result.points).toEqual(PICKUP_ROUTE.points);
    expect(result.route_key).toBe('pickup:2026-09-30T02:00:00.000Z');
    expect(result.distance_meters).toBe(4_200);
    expect(result.duration_seconds).toBe(900);
  });

  it('berpindah ke leg pengantaran begitu perjalanan dimulai, walau rute jemput masih ada', () => {
    const result = snapshot({
      status: 'trip_started',
      pickupRoute: PICKUP_ROUTE,
      dropRoute: DROP_ROUTE,
      driverPosition: DRIVER,
      driverSeenAt: '2026-09-30T02:31:00.000Z',
    });

    expect(result.leg).toBe('trip');
    expect(result.label).toBe('Menuju titik tujuan');
    expect(result.points).toEqual(DROP_ROUTE.points);
    expect(result.route_key).toBe('trip:2026-09-30T02:30:00.000Z');
  });

  it('order yang belum punya driver tetap memakai rute penumpang (jemput → tujuan)', () => {
    const result = snapshot({ status: 'pending', dropRoute: DROP_ROUTE });

    expect(result.leg).toBe('trip');
    expect(result.points).toEqual(DROP_ROUTE.points);
    expect(result.driver).toBeNull();
  });

  it('menyembunyikan posisi driver pada order yang sudah selesai atau dibatalkan', () => {
    // `drivers.last_lat` masih terisi setelah perjalanan usai, tetapi posisi itu bukan lagi
    // posisi yang berhubungan dengan order ini — penanda di peta akan menyesatkan.
    for (const status of ['completed', 'cancelled'] as const) {
      const result = snapshot({
        status,
        dropRoute: DROP_ROUTE,
        driverPosition: DRIVER,
        driverSeenAt: new Date('2026-09-30T03:00:00.000Z'),
      });

      expect(result.driver).toBeNull();
      // Rutenya sendiri tetap ditampilkan: itu catatan perjalanan yang memang terjadi.
      expect(result.points).toEqual(DROP_ROUTE.points);
    }
  });

  it('mengubah waktu posisi terakhir driver menjadi ISO, apa pun bentuk masukannya', () => {
    const dariDate = snapshot({
      status: 'trip_started',
      driverPosition: DRIVER,
      driverSeenAt: new Date('2026-09-30T02:31:00.000Z'),
    });
    expect(dariDate.driver).toEqual({ ...DRIVER, updated_at: '2026-09-30T02:31:00.000Z' });

    const dariString = snapshot({
      status: 'trip_started',
      driverPosition: DRIVER,
      driverSeenAt: '2026-09-30T02:31:00.000Z',
    });
    expect(dariString.driver?.updated_at).toBe('2026-09-30T02:31:00.000Z');
  });

  it('menganggap kolom JSONB yang tidak berbentuk rute sebagai "belum dihitung"', () => {
    const korup = [
      null,
      undefined,
      'bukan objek',
      42,
      {},
      { origin: { lat: 1, lng: 1 } },
      { origin: { lat: 'x', lng: 1 }, destination: DROP, points: [PICKUP, DROP] },
      { origin: PICKUP, destination: DROP, points: [PICKUP] },
      { origin: PICKUP, destination: DROP, points: 'bukan larik' },
    ];

    for (const value of korup) {
      const result = snapshot({ status: 'trip_started', dropRoute: value });

      expect(result.points).toBeNull();
      expect(result.route_key).toBeNull();
      expect(result.provider).toBeNull();
      expect(result.distance_meters).toBeNull();
      expect(result.duration_seconds).toBeNull();
      // Titik jemput dan tujuan tetap ada, jadi peta masih berguna tanpa garis.
      expect(result.pickup).toEqual(PICKUP);
      expect(result.drop).toEqual(DROP);
    }
  });

  it('menandai rute tanpa provider OSM sebagai fallback', () => {
    const result = snapshot({
      status: 'trip_started',
      dropRoute: { ...DROP_ROUTE, provider: 'fallback' },
    });

    expect(result.provider).toBe('fallback');
    expect(result.route_key).toBe('trip:2026-09-30T02:30:00.000Z');
  });
});
