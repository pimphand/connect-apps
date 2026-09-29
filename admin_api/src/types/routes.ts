/**
 * Kontrak rute perjalanan yang dipakai bersama oleh API, service, dan skema DB.
 *
 * Dua leg yang dikenal (lihat docs/route_tracking_flow.md):
 * - `trip`   : titik jemput → titik tujuan (rute order itu sendiri; dipakai driver
 *              untuk melihat rute penumpang sebelum ACC, dan dipakai kedua peta
 *              setelah pengantaran dimulai).
 * - `pickup` : titik awal driver → titik jemput (mulai dihitung saat order di-ACC,
 *              membentuk rute yang dijalani driver secara realtime).
 */
export const ROUTE_LEGS = ['pickup', 'trip'] as const;
export type RouteLeg = (typeof ROUTE_LEGS)[number];

/**
 * `osm` = geometri asli dari server rute OpenStreetMap.
 * `fallback` = garis lurus antara dua titik ketika penyedia rute tidak tersedia,
 * supaya peta tetap bisa menggambar sesuatu dan tidak pernah blank.
 */
export const ROUTE_PROVIDERS = ['osm', 'fallback'] as const;
export type RouteProvider = (typeof ROUTE_PROVIDERS)[number];

export interface RoutePoint {
  lat: number;
  lng: number;
}

/** Bentuk baris JSONB di `orders.pickup_route` / `orders.drop_route`. */
export interface StoredOrderRoute {
  provider: RouteProvider;
  origin: RoutePoint;
  destination: RoutePoint;
  distance_meters: number;
  duration_seconds: number;
  points: RoutePoint[];
  computed_at: string;
}

/** Label manusia untuk leg rute (dipakai respons API dan dokumentasi). */
export function routeLegLabel(leg: RouteLeg): string {
  return leg === 'pickup' ? 'Menuju titik jemput' : 'Menuju titik tujuan';
}

/** Hasil perhitungan posisi motor di atas garis rute (dipakai kedua aplikasi). */
export interface RouteProgress {
  /** Indeks titik awal segmen tempat posisi menempel. */
  index: number;
  snapped: RoutePoint;
  traveled_meters: number;
  remaining_meters: number;
  /** 0..1 terhadap panjang geometri yang tersimpan. */
  ratio: number;
  /** Arah hadap kendaraan (derajat, 0 = utara) untuk memutar ikon motor. */
  bearing_degrees: number;
  eta_seconds: number;
}
