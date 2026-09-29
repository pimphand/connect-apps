import { describe, expect, it, vi } from 'vitest';

import {
  bearingDegrees,
  buildRouteGeometry,
  buildRouteUrl,
  fetchRoute,
  routeProgress,
} from '@/lib/routing';
import { routeLegForStatus } from '@/server/route.service';

const bandung = { lat: -6.9147, lng: 107.6098 };
const dago = { lat: -6.885, lng: 107.6136 };

/** Payload OSRM tiruan dengan geometri GeoJSON dua titik. */
function osrmPayload(overrides: Record<string, unknown> = {}) {
  return {
    code: 'Ok',
    routes: [
      {
        distance: 7457.7,
        duration: 338.4,
        geometry: {
          coordinates: [
            [107.6098, -6.9147],
            [107.6136, -6.885],
          ],
        },
      },
    ],
    ...overrides,
  };
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
}

describe('URL penyedia rute', () => {
  it('memakai host routed-car dengan geometri penuh dalam format geojson', () => {
    const url = new URL(buildRouteUrl(bandung, dago));

    expect(url.host).toBe('routing.openstreetmap.de');
    expect(url.pathname).toBe('/routed-car/route/v1/driving/107.609800,-6.914700;107.613600,-6.885000');
    expect(url.searchParams.get('overview')).toBe('full');
    expect(url.searchParams.get('geometries')).toBe('geojson');
    expect(url.searchParams.get('steps')).toBe('false');
  });

  it('menulis koordinat dengan urutan lng,lat', () => {
    const [, coordinates] = new URL(buildRouteUrl({ lat: -8.593581, lng: 116.154842 }, dago)).pathname.split(
      '/v1/driving/',
    );

    expect(coordinates).toBe('116.154842,-8.593581;107.613600,-6.885000');
  });
});

describe('pengambilan rute', () => {
  it('memakai geometri asli penyedia saat berhasil', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse(osrmPayload())) as unknown as typeof fetch;

    const route = await fetchRoute(bandung, dago, { fetchImpl });

    expect(route.provider).toBe('osm');
    expect(route.distance_meters).toBe(7458);
    expect(route.duration_seconds).toBe(338);
    expect(route.points).toEqual([
      { lat: -6.9147, lng: 107.6098 },
      { lat: -6.885, lng: 107.6136 },
    ]);
  });

  it('jatuh ke garis lurus saat jaringan gagal', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const fetchImpl = vi.fn(async () => {
      throw new Error('network down');
    }) as unknown as typeof fetch;

    const route = await fetchRoute(bandung, dago, { fetchImpl });

    expect(route.provider).toBe('fallback');
    expect(route.points).toHaveLength(2);
    expect(route.distance_meters).toBeGreaterThan(3000);
    expect(route.duration_seconds).toBeGreaterThan(0);
    vi.restoreAllMocks();
  });

  it('jatuh ke garis lurus saat kode respons bukan Ok', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const fetchImpl = vi.fn(async () => jsonResponse({ code: 'NoRoute' })) as unknown as typeof fetch;

    const route = await fetchRoute(bandung, dago, { fetchImpl });

    expect(route.provider).toBe('fallback');
    vi.restoreAllMocks();
  });

  it('jatuh ke garis lurus saat geometri kosong', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const fetchImpl = vi.fn(async () =>
      jsonResponse(osrmPayload({ routes: [{ geometry: { coordinates: [] } }] })),
    ) as unknown as typeof fetch;

    const route = await fetchRoute(bandung, dago, { fetchImpl });

    expect(route.provider).toBe('fallback');
    vi.restoreAllMocks();
  });
});

describe('geometri & progres', () => {
  it('mengubah titik menjadi LineString [lng, lat]', () => {
    const geometry = buildRouteGeometry([bandung, dago]);

    expect(geometry.type).toBe('LineString');
    expect(geometry.coordinates[0]).toEqual([107.6098, -6.9147]);
  });

  it('menempelkan posisi ke garis lurus dan menghitung sisa jarak', () => {
    const points = [
      { lat: 0, lng: 0 },
      { lat: 0, lng: 0.01 },
      { lat: 0, lng: 0.02 },
    ];

    const progress = routeProgress(points, { lat: 0, lng: 0.005 }, 600);

    expect(progress).not.toBeNull();
    expect(progress?.index).toBe(0);
    expect(progress?.snapped.lat).toBeCloseTo(0, 6);
    expect(progress?.snapped.lng).toBeCloseTo(0.005, 6);
    expect(progress?.ratio).toBeCloseTo(0.25, 2);
    expect(progress?.bearing_degrees).toBeCloseTo(90, 0);
    expect(progress?.traveled_meters).toBeGreaterThan(500);
    expect(progress?.traveled_meters).toBeLessThan(600);
    expect(progress?.remaining_meters).toBeGreaterThan(1600);
    expect(progress?.eta_seconds).toBeGreaterThan(400);
    expect(progress?.eta_seconds).toBeLessThan(500);
  });

  it('memilih segmen terjauh saat geometri bolak-balik supaya ikon tidak mundur', () => {
    const points = [
      { lat: 0, lng: 0 },
      { lat: 0, lng: 0.01 },
      { lat: 0, lng: 0 },
    ];

    const progress = routeProgress(points, { lat: 0, lng: 0.005 }, 0);

    expect(progress?.index).toBe(1);
    expect(progress?.ratio).toBeCloseTo(0.75, 2);
    // Durasi 0 (tanpa data ETA penyedia) tidak boleh menghasilkan pembagian nol.
    expect(progress?.eta_seconds).toBe(0);
  });

  it('menolak geometri yang tidak bisa dipakai', () => {
    expect(routeProgress([{ lat: 0, lng: 0 }], { lat: 0, lng: 0 }, 10)).toBeNull();
    expect(routeProgress([], { lat: 0, lng: 0 }, 10)).toBeNull();
  });

  it('menghitung arah hadap utara dan timur', () => {
    expect(bearingDegrees({ lat: 0, lng: 0 }, { lat: 1, lng: 0 })).toBeCloseTo(0, 1);
    expect(bearingDegrees({ lat: 0, lng: 0 }, { lat: 0, lng: 1 })).toBeCloseTo(90, 1);
  });
});

describe('pemetaan leg rute', () => {
  it('memakai leg penjemputan selama driver menuju penumpang', () => {
    expect(routeLegForStatus('driver_assigned')).toBe('pickup');
    expect(routeLegForStatus('driver_arriving')).toBe('pickup');
    expect(routeLegForStatus('driver_arrived')).toBe('pickup');
  });

  it('memakai leg perjalanan di luar tahap penjemputan', () => {
    expect(routeLegForStatus('pending')).toBe('trip');
    expect(routeLegForStatus('searching_driver')).toBe('trip');
    expect(routeLegForStatus('trip_started')).toBe('trip');
    expect(routeLegForStatus('completed')).toBe('trip');
    expect(routeLegForStatus('cancelled')).toBe('trip');
  });
});
