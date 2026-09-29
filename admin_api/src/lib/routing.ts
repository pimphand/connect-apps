import { logger } from '@/lib/logging';
import type { RoutePoint, RouteProgress, StoredOrderRoute } from '@/types/routes';

import { distanceMeters, type LatLng } from './geo';

/**
 * Penyedia rute: OSRM publik OpenStreetMap.
 *
 * Catatan penting saat mengubah konfigurasi: profil rute ditentukan oleh HOST,
 * bukan segmen path. URL contoh `…/routed-car/route/v1/foot/…` tetap dilayani
 * sebagai mobil karena host-nya `routed-car`; segmen `foot` diabaikan server.
 * Supaya tidak menyesatkan, segmen path di sini ditulis `driving`.
 *
 * `overview=full&geometries=geojson` wajib: `overview=false` (seperti URL contoh)
 * hanya mengembalikan geometri per langkah sehingga polyline utuh tidak bisa digambar.
 */
export const ROUTING_ENDPOINT = 'https://routing.openstreetmap.de/routed-car/route/v1/driving';
export const ROUTING_USER_AGENT = 'connect-api/0.1 (openstreetmap routing client)';
export const DEFAULT_ROUTE_TIMEOUT_MS = 8_000;

/** Kecepatan rata-rata motor dalam kota (m/s) saat penyedia rute tidak tersedia. */
const FALLBACK_SPEED_MPS = 25_000 / 3600;
/** 1 derajat lintang ≈ 111,195 km (selaras dengan radius bumi di lib/geo). */
const METERS_PER_DEGREE_LAT = 111_195;

export interface FetchRouteOptions {
  timeoutMs?: number;
  /** Titik uji: memungkinkan test menyuntikkan fetch tiruan. */
  fetchImpl?: typeof fetch;
}

interface OsrmRoute {
  distance?: number;
  duration?: number;
  geometry?: { coordinates?: unknown };
}

interface OsrmResponse {
  code?: string;
  routes?: OsrmRoute[];
}

function formatCoordinate(value: number): string {
  return value.toFixed(6);
}

/**
 * URL rute dengan urutan koordinat `lng,lat` dipisah `;` (konvensi OSRM).
 * `steps=false` karena klien hanya butuh geometri, bukan instruksi belok.
 */
export function buildRouteUrl(origin: RoutePoint, destination: RoutePoint): string {
  const coordinates = `${formatCoordinate(origin.lng)},${formatCoordinate(origin.lat)};${formatCoordinate(
    destination.lng,
  )},${formatCoordinate(destination.lat)}`;

  const params = new URLSearchParams({
    overview: 'full',
    geometries: 'geojson',
    alternatives: 'false',
    steps: 'false',
  });

  return `${ROUTING_ENDPOINT}/${coordinates}?${params.toString()}`;
}

function parseOsrmPoints(payload: OsrmResponse): RoutePoint[] | null {
  if (payload.code !== 'Ok') return null;

  const coordinates = payload.routes?.[0]?.geometry?.coordinates;
  if (!Array.isArray(coordinates) || coordinates.length < 2) return null;

  const points: RoutePoint[] = [];
  for (const entry of coordinates) {
    if (!Array.isArray(entry) || entry.length < 2) continue;

    const [lng, lat] = entry as [unknown, unknown];
    if (typeof lng !== 'number' || typeof lat !== 'number') continue;
    if (!Number.isFinite(lng) || !Number.isFinite(lat)) continue;

    points.push({ lat, lng });
  }

  return points.length >= 2 ? points : null;
}

/**
 * Garis lurus sebagai jaring pengaman: peta tetap menggambar sesuatu walau
 * penyedia rute sedang tidak bisa dihubungi (tidak pernah membuat order macet).
 */
export function fallbackRoute(origin: RoutePoint, destination: RoutePoint): StoredOrderRoute {
  const distance = distanceMeters(origin, destination);

  return {
    provider: 'fallback',
    origin,
    destination,
    distance_meters: distance,
    duration_seconds: Math.round(distance / FALLBACK_SPEED_MPS),
    points: [origin, destination],
    computed_at: new Date().toISOString(),
  };
}

/**
 * Mengambil rute asli dari OpenStreetMap. Tidak pernah melempar: bila gagal
 * (timeout/lima-ratus/geometri kosong) dipakai `fallbackRoute` supaya pemanggil
 * tidak perlu menangani kegagalan jaringan.
 */
export async function fetchRoute(
  origin: RoutePoint,
  destination: RoutePoint,
  options: FetchRouteOptions = {},
): Promise<StoredOrderRoute> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const timeoutMs = options.timeoutMs ?? DEFAULT_ROUTE_TIMEOUT_MS;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const response = await fetchImpl(buildRouteUrl(origin, destination), {
      headers: { accept: 'application/json', 'user-agent': ROUTING_USER_AGENT },
      signal: controller.signal,
    });

    if (!response.ok) throw new Error(`HTTP ${response.status}`);

    const payload = (await response.json()) as OsrmResponse;
    const points = parseOsrmPoints(payload);
    if (!points) throw new Error('geometri rute tidak lengkap');

    const route = payload.routes?.[0];

    return {
      provider: 'osm',
      origin,
      destination,
      distance_meters: Math.round(route?.distance ?? distanceMeters(origin, destination)),
      duration_seconds: Math.round(route?.duration ?? 0),
      points,
      computed_at: new Date().toISOString(),
    };
  } catch (error) {
    logger.warn('route_provider_failed', {
      provider: 'osm',
      origin_lat: origin.lat,
      origin_lng: origin.lng,
      error: error instanceof Error ? error.message : String(error),
    });

    return fallbackRoute(origin, destination);
  } finally {
    clearTimeout(timer);
  }
}

export interface RouteGeometry {
  type: 'LineString';
  /** GeoJSON memakai urutan `[lng, lat]` — siap dipakai Leaflet/MapLibre. */
  coordinates: [number, number][];
}

export function buildRouteGeometry(points: readonly RoutePoint[]): RouteGeometry {
  return { type: 'LineString', coordinates: points.map((point) => [point.lng, point.lat]) };
}

interface ProjectedPoint {
  x: number;
  y: number;
}

/**
 * Proyeksi datar lokal (equirectangular) di sekitar satu titik. Cukup akurat untuk
 * skala kota dan jauh lebih murah daripada haversine di dalam loop segmen.
 */
function project(point: RoutePoint, origin: RoutePoint): ProjectedPoint {
  const metersPerDegreeLng = 111_320 * Math.cos((origin.lat * Math.PI) / 180);

  return {
    x: (point.lng - origin.lng) * metersPerDegreeLng,
    y: (point.lat - origin.lat) * METERS_PER_DEGREE_LAT,
  };
}

function segmentLength(from: ProjectedPoint, to: ProjectedPoint): number {
  return Math.hypot(to.x - from.x, to.y - from.y);
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

/** Arah hadap (initial bearing) dari `from` ke `to`, derajat 0–360 (0 = utara). */
export function bearingDegrees(from: RoutePoint, to: RoutePoint): number {
  const lat1 = (from.lat * Math.PI) / 180;
  const lat2 = (to.lat * Math.PI) / 180;
  const dLng = ((to.lng - from.lng) * Math.PI) / 180;

  const y = Math.sin(dLng) * Math.cos(lat2);
  const x = Math.cos(lat1) * Math.sin(lat2) - Math.sin(lat1) * Math.cos(lat2) * Math.cos(dLng);

  return ((Math.atan2(y, x) * 180) / Math.PI + 360) % 360;
}

/** Arah hadap ikon dari titik yang menempel di geometri menuju verteks berikutnya. */
function headingDegrees(points: readonly RoutePoint[], index: number, snapped: RoutePoint): number {
  for (let i = index + 1; i < points.length; i += 1) {
    const candidate = points[i];
    if (candidate && distanceMeters(snapped, candidate) >= 1) return bearingDegrees(snapped, candidate);
  }

  for (let i = index; i >= 0; i -= 1) {
    const candidate = points[i];
    if (candidate && distanceMeters(candidate, snapped) >= 1) return bearingDegrees(candidate, snapped);
  }

  return 0;
}

/**
 * Memproyeksikan posisi terbaru driver ke garis rute, lalu menghitung jarak yang
 * sudah ditempuh, sisa jarak, ETA, dan arah hadap ikon motor.
 *
 * Dipakai server (bukan klien) supaya peta driver dan penumpang menampilkan
 * angka yang identik. Mengembalikan null kalau geometri tidak bisa dipakai.
 */
export function routeProgress(
  points: readonly RoutePoint[],
  current: LatLng,
  durationSeconds: number,
): RouteProgress | null {
  if (points.length < 2) return null;

  const origin = points[0];
  if (!origin) return null;

  const projected = points.map((point) => project(point, origin));
  const cumulative: number[] = [0];

  for (let i = 1; i < projected.length; i += 1) {
    const previous = projected[i - 1];
    const next = projected[i];
    if (!previous || !next) continue;
    cumulative.push((cumulative[i - 1] ?? 0) + segmentLength(previous, next));
  }

  const totalDistance = cumulative[cumulative.length - 1] ?? 0;
  const position = project(current, origin);
  /** Ambang 1 m: saat dua segmen berjarak nyaris sama (rute bolak-balik), pilih
   * segmen yang lebih jauh supaya ikon motor tidak pernah terlihat mundur. */
  const tieEpsilonSq = 1;

  let best = { index: 0, t: 0, distanceSq: Number.POSITIVE_INFINITY, traveled: 0 };

  for (let i = 0; i < projected.length - 1; i += 1) {
    const from = projected[i];
    const to = projected[i + 1];
    if (!from || !to) continue;

    const abx = to.x - from.x;
    const aby = to.y - from.y;
    const lengthSq = abx * abx + aby * aby;

    const t =
      lengthSq === 0 ? 0 : clamp(((position.x - from.x) * abx + (position.y - from.y) * aby) / lengthSq, 0, 1);

    const dx = from.x + t * abx - position.x;
    const dy = from.y + t * aby - position.y;
    const distanceSq = dx * dx + dy * dy;
    const traveled = (cumulative[i] ?? 0) + t * ((cumulative[i + 1] ?? 0) - (cumulative[i] ?? 0));

    const isCloser = distanceSq < best.distanceSq - tieEpsilonSq;
    const isTie = Math.abs(distanceSq - best.distanceSq) <= tieEpsilonSq;

    if (isCloser || (isTie && traveled > best.traveled)) {
      best = { index: i, t, distanceSq, traveled };
    }
  }

  const from = points[best.index] ?? origin;
  const to = points[best.index + 1] ?? origin;

  const snapped: RoutePoint = {
    lat: from.lat + best.t * (to.lat - from.lat),
    lng: from.lng + best.t * (to.lng - from.lng),
  };

  const remaining = Math.max(totalDistance - best.traveled, 0);
  const speed = durationSeconds > 0 && totalDistance > 0 ? totalDistance / durationSeconds : 0;

  return {
    index: best.index,
    snapped,
    traveled_meters: Math.round(best.traveled),
    remaining_meters: Math.round(remaining),
    ratio: totalDistance === 0 ? 0 : clamp(best.traveled / totalDistance, 0, 1),
    bearing_degrees: Math.round(headingDegrees(points, best.index, snapped)),
    eta_seconds: speed > 0 ? Math.round(remaining / speed) : 0,
  };
}
