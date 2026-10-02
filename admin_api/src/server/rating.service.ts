import { eq, inArray, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { orderRatings, orders } from '@/db/schema';
import { businessError, conflict, notFound, validationError } from '@/lib/http/errors';

import {
  toOrderRatingDTO,
  type DriverRatingSummaryDTO,
  type OrderRatingDTO,
} from './dto';

/**
 * Penilaian penumpang terhadap driver (lihat `docs/phase3_rating.md`).
 *
 * Modul ini adalah **satu-satunya** tempat rata-rata dihitung: rata-rata selalu diturunkan
 * dari tabel `order_ratings`, tidak pernah disimpan di baris `drivers`, supaya tidak ada dua
 * sumber yang bisa menyimpang. Nilai mentah dikembalikan apa adanya (mis. 4,75); pembulatan
 * untuk tampilan dilakukan klien.
 */

/** Aturan skala dipusatkan di sini supaya service dan pesan galat tidak bisa berbeda. */
const MIN_STARS = 1;
const MAX_STARS = 5;

/** Jumlah desimal rata-rata supaya jawaban deterministik dan tidak penuh sisa float. */
function roundRating(average: number): number {
  return Math.round(average * 100) / 100;
}

function toSummary(total: number, average: number | null): DriverRatingSummaryDTO {
  const ratingCount = Number(total) || 0;
  if (ratingCount === 0 || average === null) return { rating: null, rating_count: 0 };

  return { rating: roundRating(Number(average)), rating_count: ratingCount };
}

/** Penilaian untuk satu order; `null` = belum dinilai. */
export async function getOrderRating(orderId: string): Promise<OrderRatingDTO | null> {
  const [row] = await db
    .select()
    .from(orderRatings)
    .where(eq(orderRatings.orderId, orderId))
    .limit(1);

  return row ? toOrderRatingDTO(row) : null;
}

/** Penilaian untuk beberapa order sekaligus — satu query, bukan satu per baris (hindari N+1). */
export async function getRatingsForOrderIds(orderIds: string[]): Promise<Map<string, OrderRatingDTO>> {
  if (orderIds.length === 0) return new Map();

  const rows = await db
    .select()
    .from(orderRatings)
    .where(inArray(orderRatings.orderId, [...new Set(orderIds)]));

  return new Map(rows.map((row) => [row.orderId, toOrderRatingDTO(row)]));
}

/** Rata-rata + jumlah penilaian seorang driver. */
export async function getDriverRatingSummary(driverId: string): Promise<DriverRatingSummaryDTO> {
  const [row] = await db
    .select({
      total: sql<number>`count(*)::int`,
      average: sql<number | null>`avg(${orderRatings.stars})::float8`,
    })
    .from(orderRatings)
    .where(eq(orderRatings.driverId, driverId));

  return toSummary(row?.total ?? 0, row?.average ?? null);
}

/** Rata-rata beberapa driver sekaligus (`group by driver_id`) untuk daftar tanpa N+1. */
export async function getDriverRatingSummaries(
  driverIds: string[],
): Promise<Map<string, DriverRatingSummaryDTO>> {
  const unique = [...new Set(driverIds)];
  if (unique.length === 0) return new Map();

  const rows = await db
    .select({
      driverId: orderRatings.driverId,
      total: sql<number>`count(*)::int`,
      average: sql<number | null>`avg(${orderRatings.stars})::float8`,
    })
    .from(orderRatings)
    .where(inArray(orderRatings.driverId, unique))
    .groupBy(orderRatings.driverId);

  const summaries = new Map<string, DriverRatingSummaryDTO>();
  for (const row of rows) {
    if (row.driverId) summaries.set(row.driverId, toSummary(row.total, row.average));
  }

  return summaries;
}

export interface RateOrderResult {
  rating: OrderRatingDTO;
  /** Ringkasan driver **setelah** penilaian ini, supaya klien tidak perlu memanggil ulang. */
  driver: DriverRatingSummaryDTO;
}

/**
 * Menyimpan penilaian penumpang untuk satu order.
 *
 * Aturan (docs/phase3_rating.md §4): hanya pemilik order, hanya saat `completed`, skala 1–5,
 * dan **sekali** per order. Yang terakhir dijaga unique index `order_ratings_order_idx` —
 * pemeriksaan "sudah ada" hanyalah jalan cepat untuk pesan yang lebih baik, bukan penjaganya.
 */
export async function rateOrder(input: {
  userId: string;
  orderId: string;
  stars: number;
  comment?: string | null;
}): Promise<RateOrderResult> {
  if (!Number.isInteger(input.stars) || input.stars < MIN_STARS || input.stars > MAX_STARS) {
    throw validationError({
      field_errors: { stars: `Nilai harus ${MIN_STARS}–${MAX_STARS} bintang.` },
    });
  }

  const [order] = await db.select().from(orders).where(eq(orders.id, input.orderId)).limit(1);

  // 404 juga untuk order milik orang lain supaya keberadaannya tidak bocor.
  if (!order || order.customerId !== input.userId) {
    throw notFound('Order tidak ditemukan.');
  }

  if (order.status !== 'completed') {
    throw businessError(
      'ORDER_NOT_COMPLETED',
      'Penilaian hanya bisa diberikan setelah perjalanan selesai.',
    );
  }

  // Order `completed` selalu punya driver; ini pertahanan berlapis kalau datanya tidak konsisten.
  if (!order.driverId) {
    throw businessError('ORDER_DRIVER_MISSING', 'Order ini tidak punya driver untuk dinilai.');
  }

  const existing = await getOrderRating(order.id);
  if (existing) {
    throw conflict('ORDER_ALREADY_RATED', 'Order ini sudah dinilai.', { rating: existing });
  }

  const inserted = await db
    .insert(orderRatings)
    .values({
      orderId: order.id,
      driverId: order.driverId,
      customerId: input.userId,
      stars: input.stars,
      comment: input.comment ?? null,
      createdAt: new Date(),
    })
    .onConflictDoNothing({ target: orderRatings.orderId })
    .returning({ id: orderRatings.id });

  // Balapan dua POST bersamaan: yang kalah mengembalikan penilaian yang sudah tersimpan.
  if (inserted.length === 0) {
    const raced = await getOrderRating(order.id);
    throw conflict(
      'ORDER_ALREADY_RATED',
      'Order ini sudah dinilai.',
      raced ? { rating: raced } : undefined,
    );
  }

  const [rating, driver] = await Promise.all([
    getOrderRating(order.id),
    getDriverRatingSummary(order.driverId),
  ]);

  // `rating` tidak mungkin null tepat setelah insert berhasil.
  return { rating: rating as OrderRatingDTO, driver };
}
