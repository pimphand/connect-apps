import { and, eq, inArray, isNull, lt, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, orderOffers, orders } from '@/db/schema';
import { distanceMeters } from '@/lib/geo';
import { logger } from '@/lib/logging';
import { DEFAULT_OFFER_RANKING, rankOfferCandidates } from '@/lib/offer-ranking';
import { isAvailableOrder, isOfferableServiceType, vehicleTypeForService } from '@/types/orders';

import { getDriverRatingSummaries } from './rating.service';
import {
  getOfferAllocationSettings,
  getOfferRadiusMeters,
  type OfferAllocationSettings,
} from './settings.service';

/**
 * Alokasi order ke driver berbasis gelombang (docs/phase3_rating.md §15).
 *
 * Modul ini hanya **mengurutkan dan mencatat** penawaran; kepemilikan order tetap ditentukan
 * `driverAcceptOrder` lewat UPDATE atomik. Karena itu modul ini tidak pernah menulis
 * `orders.driver_id` — kalau ada dua driver menerima tawaran yang sama, hanya satu yang bisa
 * menang di `driverAcceptOrder`.
 *
 * Skor perilaku (skor awal 100 = `1000` dalam persepuluh) disimpan di `drivers.score_x10`:
 * turun karena penalti (diam/menolak), naik karena penerimaan order. Semua dibatasi `[500, 1000]`.
 */

/** Skor minimum supaya driver yang sering kena penalti tidak terkurung selamanya. */
export const MIN_SCORE_X10 = 500;
export const MAX_SCORE_X10 = 1_000;

/** Skor dibatasi `[500, 1000]`; dipisah sebagai fungsi murni agar bisa diuji tanpa DB. */
export function clampScore(scoreX10: number): number {
  return Math.min(MAX_SCORE_X10, Math.max(MIN_SCORE_X10, Math.round(scoreX10)));
}

/** Skor setelah penalti (mis. 1000 − 5 = 995). */
export function scoreAfterPenalty(scoreX10: number, penaltyX10: number): number {
  return clampScore(scoreX10 - penaltyX10);
}

/** Skor setelah pemulihan (mis. 995 + 5 = 1000). */
export function scoreAfterRecovery(scoreX10: number, recoveryX10: number): number {
  return clampScore(scoreX10 + recoveryX10);
}

/**
 * Batas akhir jendela tawaran: `offered_at + window_seconds`.
 *
 * Dipisah sebagai fungsi murni supaya jamnya bisa diuji tanpa database maupun waktu nyata,
 * dan supaya `expires_at` di baris tawaran, timer penjadwal, dan jendela yang dilihat
 * driver selalu berasal dari perhitungan yang sama.
 */
export function offerExpiryAt(offeredAt: Date, windowSeconds: number): Date {
  return new Date(offeredAt.getTime() + Math.max(0, windowSeconds) * 1_000);
}

export interface OfferRecipient {
  driverId: string;
  distanceMeters: number;
}

export interface SelectOfferRecipientsOptions {
  /** Jumlah kandidat yang diambil; bawaan dari pengaturan gelombang. */
  limit?: number;
  /** Kecualikan driver yang sudah pernah ditawari order ini (bawaan true). */
  excludeAlreadyOffered?: boolean;
}

/**
 * Kandidat tawaran terurut untuk satu order — inti aturan "jarak → rating → skor".
 *
 * Mengembalikan paling banyak `limit` driver (bawaan `offer_wave_size`). Driver yang belum
 * punya posisi atau di luar radius tidak pernah masuk; driver yang pernah ditawari order ini
 * (kecuali diminta lain) juga tidak, sehingga gelombang berikutnya selalu orang baru.
 */
export async function selectOfferRecipients(
  orderId: string,
  options: SelectOfferRecipientsOptions = {},
): Promise<OfferRecipient[]> {
  const [order] = await db
    .select({
      id: orders.id,
      serviceType: orders.serviceType,
      pickupLat: orders.pickupLat,
      pickupLng: orders.pickupLng,
    })
    .from(orders)
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!order) return [];

  // Hanya driver berkendara yang cocok yang boleh ditawari: order mobil tidak pernah sampai
  // ke driver motor. Layanan yang tidak dikenal tidak ditawarkan ke siapa pun.
  const requiredVehicle = vehicleTypeForService(order.serviceType);
  if (!requiredVehicle) return [];

  const [radiusMeters, settings] = await Promise.all([
    getOfferRadiusMeters(),
    getOfferAllocationSettings(),
  ]);

  const rows = await db
    .select({
      id: drivers.id,
      lat: drivers.lastLat,
      lng: drivers.lastLng,
      scoreX10: drivers.scoreX10,
      lastOfferedAt: drivers.lastOfferedAt,
    })
    .from(drivers)
    .where(
      and(
        eq(drivers.isOnline, true),
        eq(drivers.status, 'active'),
        eq(drivers.vehicleType, requiredVehicle),
        isNull(drivers.deletedAt),
      ),
    );

  const positioned = rows.filter(
    (row): row is typeof row & { lat: number; lng: number } => row.lat !== null && row.lng !== null,
  );

  const excludeAlreadyOffered = options.excludeAlreadyOffered ?? true;
  const offeredDrivers = excludeAlreadyOffered
    ? new Set(
        (
          await db
            .select({ driverId: orderOffers.driverId })
            .from(orderOffers)
            .where(eq(orderOffers.orderId, orderId))
        ).map((row) => row.driverId),
      )
    : new Set<string>();

  const pickup = { lat: order.pickupLat, lng: order.pickupLng };
  const scoreById = new Map(positioned.map((row) => [row.id, row.scoreX10]));
  const lastOfferedById = new Map(positioned.map((row) => [row.id, row.lastOfferedAt]));

  const inRange = positioned
    .filter((row) => !offeredDrivers.has(row.id))
    .map((row) => ({
      driverId: row.id,
      distanceMeters: distanceMeters({ lat: row.lat, lng: row.lng }, pickup),
    }))
    .filter((entry) => entry.distanceMeters <= radiusMeters);

  if (inRange.length === 0) return [];

  const summaries = await getDriverRatingSummaries(inRange.map((entry) => entry.driverId));

  const ranked = rankOfferCandidates(
    inRange.map((entry) => {
      const summary = summaries.get(entry.driverId);
      return {
        driverId: entry.driverId,
        distanceMeters: entry.distanceMeters,
        rating: summary?.rating ?? null,
        ratingCount: summary?.rating_count ?? 0,
        scoreX10: scoreById.get(entry.driverId) ?? MAX_SCORE_X10,
        lastOfferedAt: lastOfferedById.get(entry.driverId) ?? null,
      };
    }),
    {
      distanceTierMeters: settings.distance_tier_meters,
      ratingPrior: DEFAULT_OFFER_RANKING.ratingPrior,
      ratingPriorWeight: DEFAULT_OFFER_RANKING.ratingPriorWeight,
    },
    options.limit ?? settings.wave_size,
  );

  return ranked.map((entry) => ({
    driverId: entry.driverId,
    distanceMeters: entry.distanceMeters,
  }));
}

/**
 * Mencatat satu gelombang tawaran: baris `order_offers` + `last_offered_at`/`offers_received`.
 *
 * Baris ganda dicegah `unique(order_id, driver_id)`, jadi memanggil ini dua kali aman.
 */
export async function recordOfferWave(input: {
  orderId: string;
  wave: number;
  recipients: readonly OfferRecipient[];
  settings?: OfferAllocationSettings;
  now?: Date;
}): Promise<{ expiresAt: Date | null }> {
  if (input.recipients.length === 0) return { expiresAt: null };

  const settings = input.settings ?? (await getOfferAllocationSettings());
  const now = input.now ?? new Date();
  const expiresAt = offerExpiryAt(now, settings.window_seconds);
  const driverIds = input.recipients.map((entry) => entry.driverId);

  await db
    .insert(orderOffers)
    .values(
      input.recipients.map((entry) => ({
        orderId: input.orderId,
        driverId: entry.driverId,
        wave: input.wave,
        status: 'offered' as const,
        offeredAt: now,
        expiresAt,
      })),
    )
    .onConflictDoNothing({ target: [orderOffers.orderId, orderOffers.driverId] });

  await db
    .update(drivers)
    .set({
      lastOfferedAt: now,
      offersReceived: sql`${drivers.offersReceived} + 1`,
    })
    .where(inArray(drivers.id, driverIds));

  return { expiresAt };
}

/** Menandai driver sebagai penerima order: tawaran aktif jadi `accepted`, sisanya `superseded`. */
export async function recordOfferAccepted(input: {
  orderId: string;
  driverId: string;
  settings?: OfferAllocationSettings;
}): Promise<void> {
  const settings = input.settings ?? (await getOfferAllocationSettings());
  const now = new Date();

  await db
    .update(orderOffers)
    .set({ status: 'accepted', respondedAt: now })
    .where(
      and(
        eq(orderOffers.orderId, input.orderId),
        eq(orderOffers.driverId, input.driverId),
        eq(orderOffers.status, 'offered'),
      ),
    );

  // Tawaran gelombang lain untuk order yang sama tidak lagi berlaku (driver sudah dapat).
  await db
    .update(orderOffers)
    .set({ status: 'superseded', respondedAt: now })
    .where(and(eq(orderOffers.orderId, input.orderId), eq(orderOffers.status, 'offered')));

  await db
    .update(drivers)
    .set({
      offersAccepted: sql`${drivers.offersAccepted} + 1`,
      scoreX10: sql`LEAST(${MAX_SCORE_X10}, ${drivers.scoreX10} + ${settings.score_recovery_per_order_x10})`,
    })
    .where(eq(drivers.id, input.driverId));
}

/** Driver menolak tawaran eksplisit: penalti diterapkan **sekali** (dijaga status tawaran). */
export async function recordOfferDeclined(input: {
  orderId: string;
  driverId: string;
  settings?: OfferAllocationSettings;
}): Promise<void> {
  const settings = input.settings ?? (await getOfferAllocationSettings());
  const now = new Date();

  const updated = await db
    .update(orderOffers)
    .set({ status: 'declined', respondedAt: now })
    .where(
      and(
        eq(orderOffers.orderId, input.orderId),
        eq(orderOffers.driverId, input.driverId),
        eq(orderOffers.status, 'offered'),
      ),
    )
    .returning({ id: orderOffers.id });

  if (updated.length === 0) return;

  await db
    .update(drivers)
    .set({
      scoreX10: sql`GREATEST(${MIN_SCORE_X10}, ${drivers.scoreX10} - ${settings.penalty_decline_x10})`,
    })
    .where(eq(drivers.id, input.driverId));
}

/**
 * Driver menolak sebuah order, baik dari tawaran yang sedang aktif maupun dari daftar.
 *
 * - Tawaran gelombang yang masih `offered` → berubah `declined` dan **penalti menolak**
 *   diterapkan sekali (conditional UPDATE, jadi menekan tombol dua kali tidak menambah penalti).
 * - Tidak ada tawaran aktif (order ditemukan lewat daftar/siaran radius) → cukup dicatat
 *   `declined` supaya `unique(order_id, driver_id)` dan saringan kandidat mengeluarkannya dari
 *   tawaran berikutnya; **tanpa penalti**, karena ia tidak sedang dalam jendela tawaran.
 */
export async function recordOfferDeclinedOrExcluded(input: {
  orderId: string;
  driverId: string;
}): Promise<void> {
  const settings = await getOfferAllocationSettings();
  const now = new Date();

  const updated = await db
    .update(orderOffers)
    .set({ status: 'declined', respondedAt: now })
    .where(
      and(
        eq(orderOffers.orderId, input.orderId),
        eq(orderOffers.driverId, input.driverId),
        eq(orderOffers.status, 'offered'),
      ),
    )
    .returning({ id: orderOffers.id });

  if (updated.length > 0) {
    await db
      .update(drivers)
      .set({
        scoreX10: sql`GREATEST(${MIN_SCORE_X10}, ${drivers.scoreX10} - ${settings.penalty_decline_x10})`,
      })
      .where(eq(drivers.id, input.driverId));
    return;
  }

  await db
    .insert(orderOffers)
    .values({
      orderId: input.orderId,
      driverId: input.driverId,
      // `wave` 0 = bukan bagian gelombang terarah; hanya penanda "driver ini sudah menolak".
      wave: 0,
      status: 'declined' as const,
      offeredAt: now,
      expiresAt: now,
      respondedAt: now,
    })
    .onConflictDoNothing({ target: [orderOffers.orderId, orderOffers.driverId] });
}

/** Satu tawaran yang sudah kedaluwarsa; dipakai untuk memberi tahu driver yang tidak merespons. */
export interface ExpiredOffer {
  orderId: string;
  driverId: string;
}

export interface OfferSweep {
  /** Baris yang benar-benar berpindah ke `expired` (penalti diterapkan tepat sekali). */
  penalties: number;
  /** Baris yang berpindah — hanya ini yang perlu diberi tahu, bukan seluruh baris basi. */
  transitioned: ExpiredOffer[];
  /** Semua order yang punya tawaran kedaluwarsa (untuk penjadwal gelombang). */
  orderIds: string[];
}

/**
 * Menyapu tawaran yang melewati jendelanya: tandai `expired` dan kenakan penalti **sekali** pada
 * driver yang tidak merespons. Penalti hanya ditulis bila conditional UPDATE berhasil, jadi
 * alarm/cron yang berjalan bersamaan tidak pernah menambah penalti dua kali.
 *
 * `onlyOrderId` mempersempit ke satu order — itulah jalur yang dipakai timer per order
 * (lihat `offer-scheduler.service.ts`).
 */
async function sweepExpiredOffers(now: Date, onlyOrderId?: string): Promise<OfferSweep> {
  const settings = await getOfferAllocationSettings();
  const conditions = [eq(orderOffers.status, 'offered'), lt(orderOffers.expiresAt, now)];
  if (onlyOrderId) conditions.push(eq(orderOffers.orderId, onlyOrderId));

  const stale = await db
    .select({ id: orderOffers.id, driverId: orderOffers.driverId, orderId: orderOffers.orderId })
    .from(orderOffers)
    .where(and(...conditions));

  if (stale.length === 0) return { penalties: 0, transitioned: [], orderIds: [] };

  const transitioned: ExpiredOffer[] = [];
  for (const offer of stale) {
    const expired = await db
      .update(orderOffers)
      .set({ status: 'expired', respondedAt: now })
      .where(and(eq(orderOffers.id, offer.id), eq(orderOffers.status, 'offered')))
      .returning({ id: orderOffers.id });

    if (expired.length === 0) continue;

    transitioned.push({ orderId: offer.orderId, driverId: offer.driverId });
    await db
      .update(drivers)
      .set({
        scoreX10: sql`GREATEST(${MIN_SCORE_X10}, ${drivers.scoreX10} - ${settings.penalty_silent_x10})`,
      })
      .where(eq(drivers.id, offer.driverId));
  }

  return {
    penalties: transitioned.length,
    transitioned,
    orderIds: [...new Set(stale.map((offer) => offer.orderId))],
  };
}

/** Sapuan global untuk cron; `orderIds` menentukan order mana yang perlu gelombang berikutnya. */
export async function sweepExpiredOfferWaves(now = new Date()): Promise<{
  expired: number;
  penalties: number;
  orderIds: string[];
  transitioned: ExpiredOffer[];
}> {
  const sweep = await sweepExpiredOffers(now);

  return {
    expired: sweep.transitioned.length,
    penalties: sweep.penalties,
    orderIds: sweep.orderIds,
    transitioned: sweep.transitioned,
  };
}

/** Sapuan satu order untuk timer penjadwal: mengembalikan driver yang tawarannya habis. */
export async function sweepExpiredOffersForOrder(
  orderId: string,
  now = new Date(),
): Promise<ExpiredOffer[]> {
  const sweep = await sweepExpiredOffers(now, orderId);
  return sweep.transitioned;
}

/**
 * Apakah order ini masih layak ditawarkan: belum punya driver, statusnya masih menunggu, dan
 * layanannya dilayani versi aplikasi driver ini. Dipakai penjadwal sebelum memulai gelombang
 * atau jatuh ke siaran radius, supaya order yang sudah diambil/dibatalkan tidak diurus lagi.
 */
export async function isOrderOfferable(orderId: string): Promise<boolean> {
  const [row] = await db
    .select({ status: orders.status, driverId: orders.driverId, serviceType: orders.serviceType })
    .from(orders)
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!row) return false;

  return isAvailableOrder(row.status, row.driverId) && isOfferableServiceType(row.serviceType);
}

/** Pemulihan skor berkala: driver online yang skornya di bawah maksimum naik perlahan. */
export async function recoverDriverScores(): Promise<number> {
  const settings = await getOfferAllocationSettings();

  const updated = await db
    .update(drivers)
    .set({
      scoreX10: sql`LEAST(${MAX_SCORE_X10}, ${drivers.scoreX10} + ${settings.score_recovery_per_minute_x10})`,
    })
    .where(
      and(
        eq(drivers.isOnline, true),
        isNull(drivers.deletedAt),
        lt(drivers.scoreX10, MAX_SCORE_X10),
      ),
    )
    .returning({ id: drivers.id });

  return updated.length;
}

/** Apakah order ini sedang punya tawaran aktif (gelombang berjalan). */
export async function hasActiveOffer(orderId: string): Promise<boolean> {
  const [row] = await db
    .select({ id: orderOffers.id })
    .from(orderOffers)
    .where(and(eq(orderOffers.orderId, orderId), eq(orderOffers.status, 'offered')))
    .limit(1);

  return Boolean(row);
}

/** Nomor gelombang berikutnya untuk satu order (1 bila belum ada tawaran sama sekali). */
export async function nextWaveNumber(orderId: string): Promise<number> {
  const [row] = await db
    .select({ wave: sql<number | null>`MAX(${orderOffers.wave})::int` })
    .from(orderOffers)
    .where(eq(orderOffers.orderId, orderId));

  return (row?.wave ?? 0) + 1;
}

/**
 * Mencatat penerimaan order tanpa mengganggu alur utama.
 *
 * Pencatatan skor adalah efek samping: kalau gagal (mis. tabel `order_offers` belum
 * termigrasi), order tetap diterima — kegagalannya cukup dicatat di log.
 */
export async function recordOfferAcceptedBestEffort(input: {
  orderId: string;
  driverId: string;
}): Promise<void> {
  try {
    await recordOfferAccepted(input);
  } catch (error) {
    logger.warn('offer_accept_record_failed', {
      order_id: input.orderId,
      driver_id: input.driverId,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}
