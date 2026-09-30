import { and, eq, isNull } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, orders } from '@/db/schema';
import { isAppError } from '@/lib/http/errors';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { logger } from '@/lib/logging';
import { fetchRoute, routeProgress } from '@/lib/routing';
import { DRIVER_TRACKED_STATUSES, type OrderStatus } from '@/types/orders';
import type { ChannelDriverLocationEvent, ChannelRouteSummary } from '@/types/realtime';
import { routeLegLabel, type RouteLeg, type RoutePoint, type RouteProvider, type StoredOrderRoute } from '@/types/routes';

import { toOrderRouteDTO, type OrderRouteDTO, type OrderRow, type RouteProgressDTO } from './dto';

/**
 * Batas pemanggilan penyedia rute publik per order+leg. Rute hanya dihitung saat
 * cache kosong, jadi batas ini semata jaring pengaman kalau ada klien yang memaksa
 * hitung ulang.
 */
export const ROUTE_PROVIDER_RATE_LIMIT = { limit: 30, windowSeconds: 60 } as const;

/**
 * Batas waktu saat rute disiapkan di tengah aksi utama (ACC / mulai pengantaran).
 * Normalnya penyedia menjawab < 1 detik; batas pendek ini menjaga agar ACC order
 * tidak pernah tertahan lama hanya karena penyedia rute sedang lambat.
 */
const WARMUP_TIMEOUT_MS = 4_000;

/**
 * Leg mana yang ditampilkan untuk sebuah status order:
 * - sebelum/selama penjemputan (driver_assigned…driver_arrived) → rute driver ke penumpang;
 * - sebelum ada driver dan setelah pengantaran dimulai → rute penumpang (jemput → tujuan).
 */
export function routeLegForStatus(status: OrderStatus): RouteLeg {
  switch (status) {
    case 'driver_assigned':
    case 'driver_arriving':
    case 'driver_arrived':
      return 'pickup';
    default:
      return 'trip';
  }
}

export interface EnsuredOrderRoute {
  route: StoredOrderRoute;
  /** true = diambil dari kolom order (tidak memanggil penyedia rute). */
  cached: boolean;
}

export interface ResolvedOrderRoute {
  route: OrderRouteDTO;
  progress: RouteProgressDTO | null;
}

function isPoint(value: unknown): value is RoutePoint {
  if (!value || typeof value !== 'object') return false;

  const point = value as Partial<RoutePoint>;
  return Number.isFinite(point.lat) && Number.isFinite(point.lng);
}

/**
 * Kolom JSONB bisa berisi apa saja (diisi versi kode lain/korup), jadi bentuknya
 * divalidasi sebelum dipakai — data yang tidak layak diperlakukan sebagai cache kosong.
 */
function asStoredRoute(value: unknown): StoredOrderRoute | null {
  if (!value || typeof value !== 'object') return null;

  const candidate = value as Partial<StoredOrderRoute>;
  if (!isPoint(candidate.origin) || !isPoint(candidate.destination)) return null;
  if (!Array.isArray(candidate.points)) return null;

  const points = candidate.points.filter(isPoint);
  if (points.length < 2) return null;

  return {
    provider: candidate.provider === 'osm' ? 'osm' : 'fallback',
    origin: candidate.origin,
    destination: candidate.destination,
    distance_meters: Math.max(0, Math.round(Number(candidate.distance_meters) || 0)),
    duration_seconds: Math.max(0, Math.round(Number(candidate.duration_seconds) || 0)),
    points,
    computed_at: typeof candidate.computed_at === 'string' ? candidate.computed_at : new Date().toISOString(),
  };
}

/** Posisi terakhir driver; null kalau driver belum pernah mengirim lokasi. */
async function loadDriverPosition(driverId: string | null): Promise<RoutePoint | null> {
  if (!driverId) return null;

  const [row] = await db
    .select({ lat: drivers.lastLat, lng: drivers.lastLng })
    .from(drivers)
    .where(eq(drivers.id, driverId))
    .limit(1);

  if (!row || row.lat === null || row.lng === null) return null;

  return { lat: row.lat, lng: row.lng };
}

function routeEndpoints(
  order: OrderRow,
  leg: RouteLeg,
  driverPosition: RoutePoint | null,
): { origin: RoutePoint; destination: RoutePoint } | null {
  const pickup = { lat: order.pickupLat, lng: order.pickupLng };

  if (leg === 'trip') {
    return { origin: pickup, destination: { lat: order.dropLat, lng: order.dropLng } };
  }

  // Leg penjemputan selalu berangkat dari titik driver saat order diterima.
  if (!driverPosition) return null;

  return { origin: driverPosition, destination: pickup };
}

/**
 * Menyimpan rute hanya kalau kolomnya masih kosong (`IS NULL`), sehingga dua
 * request bersamaan tidak saling menimpa; pemenang lomba dibaca ulang.
 */
async function persistRoute(orderId: string, leg: RouteLeg, route: StoredOrderRoute): Promise<StoredOrderRoute | null> {
  const now = new Date();

  if (leg === 'pickup') {
    const [updated] = await db
      .update(orders)
      .set({ pickupRoute: route, updatedAt: now })
      .where(and(eq(orders.id, orderId), isNull(orders.pickupRoute)))
      .returning({ pickupRoute: orders.pickupRoute });

    if (updated) return asStoredRoute(updated.pickupRoute);

    const [fresh] = await db.select({ pickupRoute: orders.pickupRoute }).from(orders).where(eq(orders.id, orderId)).limit(1);
    return asStoredRoute(fresh?.pickupRoute ?? null);
  }

  const [updated] = await db
    .update(orders)
    .set({ dropRoute: route, updatedAt: now })
    .where(and(eq(orders.id, orderId), isNull(orders.dropRoute)))
    .returning({ dropRoute: orders.dropRoute });

  if (updated) return asStoredRoute(updated.dropRoute);

  const [fresh] = await db.select({ dropRoute: orders.dropRoute }).from(orders).where(eq(orders.id, orderId)).limit(1);
  return asStoredRoute(fresh?.dropRoute ?? null);
}

/**
 * Mengembalikan rute tersimpan untuk satu leg, dan menghitungnya sekali kalau belum ada.
 * Mengembalikan null kalau rute memang belum bisa dibuat (mis. posisi driver belum ada).
 */
export async function ensureOrderRoute(
  order: OrderRow,
  leg: RouteLeg,
  options: { driverPosition?: RoutePoint | null | undefined; timeoutMs?: number | undefined } = {},
): Promise<EnsuredOrderRoute | null> {
  const stored = asStoredRoute(leg === 'pickup' ? order.pickupRoute : order.dropRoute);
  if (stored) return { route: stored, cached: true };

  const driverPosition =
    options.driverPosition !== undefined ? options.driverPosition : await loadDriverPosition(order.driverId);
  const endpoints = routeEndpoints(order, leg, driverPosition);
  if (!endpoints) return null;

  try {
    await enforceRateLimit({ bucket: `route:provider:${order.id}:${leg}`, ...ROUTE_PROVIDER_RATE_LIMIT });
  } catch (error) {
    // Penyedia publik tidak boleh dibanjiri; saat batas tercapai kita hanya
    // kehilangan polyline (route: null), bukan seluruh request.
    if (isAppError(error) && error.code === 'RATE_LIMITED') {
      logger.warn('route_rate_limited', { order_id: order.id, leg });
      return null;
    }

    throw error;
  }

  const computed = await fetchRoute(endpoints.origin, endpoints.destination, { timeoutMs: options.timeoutMs });
  const persisted = await persistRoute(order.id, leg, computed);

  if (persisted && persisted.computed_at !== computed.computed_at) return { route: persisted, cached: true };

  return { route: persisted ?? computed, cached: false };
}

/**
 * Menyiapkan rute tanpa pernah menggagalkan aksi utama (ACC order / mulai
 * pengantaran). Kegagalan cukup tercatat di log.
 */
export async function warmOrderRoute(
  order: OrderRow,
  leg: RouteLeg,
  driverPosition?: RoutePoint | null,
): Promise<void> {
  try {
    await ensureOrderRoute(order, leg, { driverPosition, timeoutMs: WARMUP_TIMEOUT_MS });
  } catch (error) {
    logger.warn('route_warmup_failed', {
      order_id: order.id,
      leg,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Rute + progres untuk satu order. Peta driver dan penumpang memanggil jalur ini
 * sehingga keduanya menerima geometri, sisa jarak, dan ETA yang identik.
 */
export async function resolveOrderRoute(input: {
  order: OrderRow;
  leg: RouteLeg;
  driverPosition?: RoutePoint | null | undefined;
  includePoints?: boolean | undefined;
}): Promise<ResolvedOrderRoute | null> {
  const driverPosition =
    input.driverPosition !== undefined ? input.driverPosition : await loadDriverPosition(input.order.driverId);

  const ensured = await ensureOrderRoute(input.order, input.leg, { driverPosition });
  if (!ensured) return null;

  const progress = driverPosition
    ? routeProgress(ensured.route.points, driverPosition, ensured.route.duration_seconds)
    : null;

  return {
    route: toOrderRouteDTO({
      orderId: input.order.id,
      status: input.order.status,
      leg: input.leg,
      route: ensured.route,
      cached: ensured.cached,
      includePoints: input.includePoints ?? true,
    }),
    progress,
  };
}

/**
 * Rute + posisi driver untuk **halaman baca-saja** (detail order di dashboard).
 *
 * `points` null berarti rute leg ini belum pernah dihitung — bukan galat. Halaman ini tidak
 * memanggil penyedia rute: membuka halaman order tidak boleh menimbulkan permintaan keluar
 * dan biaya yang tidak diminta staf, jadi yang tampil hanya geometri yang memang sudah
 * tersimpan dari perjalanan itu. Titik jemput dan tujuan tetap dikirim, sehingga peta masih
 * berguna (dua penanda) meski garisnya belum ada.
 *
 * `driver` juga null di luar tahap yang dilacak (`DRIVER_TRACKED_STATUSES`), walaupun
 * `drivers.last_lat` masih terisi: pada order yang sudah selesai atau dibatalkan, posisi
 * terakhir driver bukan lagi posisi yang berhubungan dengan order ini.
 */
export interface OrderRouteSnapshot {
  leg: RouteLeg;
  label: string;
  pickup: RoutePoint;
  drop: RoutePoint;
  points: RoutePoint[] | null;
  /** Kunci untuk peta (`leg:computed_at`); berubah berarti garis harus digambar ulang. */
  route_key: string | null;
  provider: RouteProvider | null;
  distance_meters: number | null;
  duration_seconds: number | null;
  driver: { lat: number; lng: number; updated_at: string | null } | null;
}

/**
 * Bagian murni dari snapshot rute — dipisah supaya keputusannya bisa diuji tanpa database:
 * kolom JSONB bisa berisi bentuk apa pun (versi kode lain, data korup), dan leg yang dipakai
 * harus mengikuti status order saat itu.
 */
export function buildOrderRouteSnapshot(input: {
  status: OrderStatus;
  pickup: RoutePoint;
  drop: RoutePoint;
  pickupRoute: unknown;
  dropRoute: unknown;
  driverPosition: RoutePoint | null;
  driverSeenAt: Date | string | null;
}): OrderRouteSnapshot {
  const leg = routeLegForStatus(input.status);
  const stored = asStoredRoute(leg === 'pickup' ? input.pickupRoute : input.dropRoute);

  return {
    leg,
    label: routeLegLabel(leg),
    pickup: input.pickup,
    drop: input.drop,
    points: stored?.points ?? null,
    route_key: stored ? `${leg}:${stored.computed_at}` : null,
    provider: stored?.provider ?? null,
    distance_meters: stored?.distance_meters ?? null,
    duration_seconds: stored?.duration_seconds ?? null,
    driver:
      input.driverPosition && DRIVER_TRACKED_STATUSES.includes(input.status)
        ? { ...input.driverPosition, updated_at: toIsoOrNull(input.driverSeenAt) }
        : null,
  };
}

function toIsoOrNull(value: Date | string | null): string | null {
  if (!value) return null;

  return value instanceof Date ? value.toISOString() : value;
}

/** Snapshot rute satu order; null kalau ordernya tidak ada (pemanggil yang memilih galatnya). */
export async function getOrderRouteSnapshot(
  orderId: string,
): Promise<OrderRouteSnapshot | null> {
  const [row] = await db
    .select({
      status: orders.status,
      pickupLat: orders.pickupLat,
      pickupLng: orders.pickupLng,
      dropLat: orders.dropLat,
      dropLng: orders.dropLng,
      pickupRoute: orders.pickupRoute,
      dropRoute: orders.dropRoute,
      driverLat: drivers.lastLat,
      driverLng: drivers.lastLng,
      driverSeenAt: drivers.lastSeenAt,
    })
    .from(orders)
    .leftJoin(drivers, eq(drivers.id, orders.driverId))
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!row) return null;

  return buildOrderRouteSnapshot({
    status: row.status,
    pickup: { lat: row.pickupLat, lng: row.pickupLng },
    drop: { lat: row.dropLat, lng: row.dropLng },
    pickupRoute: row.pickupRoute,
    dropRoute: row.dropRoute,
    driverPosition:
      row.driverLat === null || row.driverLng === null
        ? null
        : { lat: row.driverLat, lng: row.driverLng },
    driverSeenAt: row.driverSeenAt,
  });
}

/** Ringkasan rute tanpa geometri: event realtime cukup membawa identitas rute. */
function toChannelRouteSummary(
  order: OrderRow,
  leg: RouteLeg,
  ensured: EnsuredOrderRoute,
): ChannelRouteSummary {
  const dto = toOrderRouteDTO({
    orderId: order.id,
    status: order.status,
    leg,
    route: ensured.route,
    cached: ensured.cached,
    includePoints: false,
  });

  return {
    leg: dto.leg,
    label: dto.label,
    provider: dto.provider,
    origin: dto.origin,
    destination: dto.destination,
    distance_meters: dto.distance_meters,
    duration_seconds: dto.duration_seconds,
    computed_at: dto.computed_at,
    cached: dto.cached,
  };
}

/**
 * Event `driver.location` untuk kanal realtime: posisi baru + progres ikon motor
 * (posisi yang sudah ditempelkan ke rute, sisa jarak, ETA, arah hadap).
 *
 * Geometri tidak ikut dikirim — klien memakainya dari snapshot `track` dan
 * menggambar ulang hanya kalau `route.computed_at` berubah.
 */
export async function buildDriverLocationEvent(input: {
  orderId: string;
  driverPosition: RoutePoint;
  at: string;
}): Promise<ChannelDriverLocationEvent | null> {
  const [order] = await db.select().from(orders).where(eq(orders.id, input.orderId)).limit(1);
  if (!order) return null;

  const leg = routeLegForStatus(order.status);
  const ensured = await ensureOrderRoute(order, leg, {
    driverPosition: input.driverPosition,
    timeoutMs: WARMUP_TIMEOUT_MS,
  });

  const progress = ensured
    ? routeProgress(ensured.route.points, input.driverPosition, ensured.route.duration_seconds)
    : null;

  return {
    type: 'driver.location',
    order_id: order.id,
    status: order.status,
    driver_location: {
      lat: input.driverPosition.lat,
      lng: input.driverPosition.lng,
      updated_at: input.at,
    },
    route: ensured ? toChannelRouteSummary(order, leg, ensured) : null,
    progress,
    at: input.at,
  };
}
