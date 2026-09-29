import { randomUUID } from 'node:crypto';

import { and, desc, eq, gt, gte, lte, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import { voucherRedemptions, vouchers } from '@/db/schema';
import { businessError, conflict, notFound } from '@/lib/http/errors';
import { assertRupiah } from '@/lib/money';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';

import { toVoucherDTO, type VoucherDTO, type VoucherRow } from './dto';
import { cursorCondition } from './paging';

export interface VoucherRules {
  type: VoucherRow['type'];
  value: number;
  maxDiscount: number | null;
}

/** Diskon tidak pernah melebihi tarif itu sendiri. */
export function computeVoucherDiscount(voucher: VoucherRules, fare: number): number {
  const raw =
    voucher.type === 'fixed'
      ? voucher.value
      : Math.round((fare * voucher.value) / 100);

  const capped = voucher.maxDiscount === null ? raw : Math.min(raw, voucher.maxDiscount);
  return assertRupiah(Math.max(Math.min(capped, fare), 0));
}

export interface VoucherApplication {
  voucherId: string;
  code: string;
  discount: number;
}

function assertVoucherUsable(voucher: VoucherRow, fare: number, now: Date): void {
  if (!voucher.isActive) {
    throw businessError('VOUCHER_NOT_APPLICABLE', 'Voucher ini sedang tidak aktif.');
  }
  if (now < voucher.startsAt) {
    throw businessError('VOUCHER_NOT_APPLICABLE', 'Voucher ini belum berlaku.');
  }
  if (now > voucher.endsAt) {
    throw businessError('VOUCHER_NOT_APPLICABLE', 'Voucher ini sudah kedaluwarsa.');
  }
  if (voucher.usedCount >= voucher.quota) {
    throw conflict('VOUCHER_QUOTA_EXHAUSTED', 'Kuota voucher ini sudah habis.');
  }
  if (fare < voucher.minFare) {
    throw businessError(
      'VOUCHER_MIN_FARE_NOT_MET',
      'Belum memenuhi minimum transaksi untuk voucher ini.',
      { min_fare: voucher.minFare, fare },
    );
  }
}

export async function validateVoucherForUser(input: {
  code: string;
  userId: string;
  fare: number;
  now?: Date;
}): Promise<VoucherApplication> {
  const now = input.now ?? new Date();
  const code = input.code.trim().toUpperCase();

  const [voucher] = await db.select().from(vouchers).where(eq(vouchers.code, code)).limit(1);
  if (!voucher) {
    throw businessError('VOUCHER_NOT_APPLICABLE', 'Kode voucher tidak ditemukan.');
  }

  assertVoucherUsable(voucher, input.fare, now);

  const [used] = await db
    .select({ id: voucherRedemptions.id })
    .from(voucherRedemptions)
    .where(and(eq(voucherRedemptions.voucherId, voucher.id), eq(voucherRedemptions.userId, input.userId)))
    .limit(1);

  if (used) {
    throw conflict('VOUCHER_ALREADY_USED', 'Voucher ini sudah pernah Anda pakai.');
  }

  return {
    voucherId: voucher.id,
    code: voucher.code,
    discount: computeVoucherDiscount(voucher, input.fare),
  };
}

export interface AvailableVoucherDTO extends VoucherDTO {
  /** Diskon rupiah untuk tarif yang dikirim; `null` kalau tarif belum diketahui. */
  discount: number | null;
}

/**
 * Voucher yang bisa dipakai penumpang ini.
 *
 * `fare` menentukan dua hal: penyaringan `min_fare` dan perkiraan `discount`.
 * Dipanggil **tanpa** `fare` (layar Promo, pengguna belum memilih rute) berarti
 * "tampilkan semua voucher yang bisa dipakai": filter minimum transaksi dilewati dan
 * `discount` bernilai `null` supaya klien menampilkan manfaat voucher apa adanya
 * (mis. "20%" atau "Potongan Rp 5.000"), bukan angka diskon yang dikira-kira.
 */
export async function listAvailableVouchers(input: {
  userId: string;
  fare?: number | undefined;
  now?: Date;
  limit?: number;
}): Promise<AvailableVoucherDTO[]> {
  const now = input.now ?? new Date();
  const limit = Math.min(input.limit ?? 20, 50);
  const fare = input.fare;

  const conditions: SQL[] = [
    eq(vouchers.isActive, true),
    lte(vouchers.startsAt, now),
    gte(vouchers.endsAt, now),
    gt(vouchers.quota, vouchers.usedCount),
    sql`NOT EXISTS (
      SELECT 1 FROM ${voucherRedemptions}
      WHERE ${voucherRedemptions.voucherId} = ${vouchers.id}
        AND ${voucherRedemptions.userId} = ${input.userId}
    )`,
  ];

  // Tanpa tarif, voucher dengan minimum transaksi tetap ditampilkan — pengguna
  // berhak tahu voucher itu ada, dan minimumnya tertulis di kartu voucher.
  if (fare !== undefined) conditions.push(lte(vouchers.minFare, fare));

  const rows = await db
    .select()
    .from(vouchers)
    .where(and(...conditions))
    .orderBy(desc(vouchers.createdAt))
    .limit(limit);

  return rows.map((row) => ({
    ...toVoucherDTO(row),
    discount: fare === undefined ? null : computeVoucherDiscount(row, fare),
  }));
}

/**
 * Kuota dikunci dengan UPDATE bersyarat supaya dua order bersamaan tidak bisa
 * memakai slot terakhir yang sama. Ini langkah atomik, terpisah dari insert order.
 */
export async function reserveVoucherUsage(voucherId: string): Promise<void> {
  const updated = await db
    .update(vouchers)
    .set({ usedCount: sql`${vouchers.usedCount} + 1`, updatedAt: new Date() })
    .where(and(eq(vouchers.id, voucherId), sql`${vouchers.usedCount} < ${vouchers.quota}`))
    .returning({ id: vouchers.id });

  if (updated.length === 0) {
    throw conflict('VOUCHER_QUOTA_EXHAUSTED', 'Kuota voucher ini sudah habis.');
  }
}

/** Kompensasi kalau pembuatan order gagal setelah kuota terkunci. */
export async function releaseVoucherUsage(voucherId: string): Promise<void> {
  await db
    .update(vouchers)
    .set({ usedCount: sql`GREATEST(${vouchers.usedCount} - 1, 0)`, updatedAt: new Date() })
    .where(eq(vouchers.id, voucherId));
}

export interface VoucherFilters {
  cursor?: string | undefined;
  limit?: string | number | undefined;
  isActive?: boolean | undefined;
  search?: string | undefined;
}

export async function listVouchers(
  filters: VoucherFilters,
): Promise<{ items: VoucherDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(filters.limit);
  const cursor = filters.cursor ? decodeCursor(filters.cursor) : null;

  const conditions: SQL[] = [];
  const cursorWhere = cursorCondition(vouchers.createdAt, vouchers.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);
  if (filters.isActive !== undefined) conditions.push(eq(vouchers.isActive, filters.isActive));
  if (filters.search) conditions.push(sql`${vouchers.code} ILIKE ${`%${filters.search.toUpperCase()}%`}`);

  const rows = await db
    .select()
    .from(vouchers)
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(desc(vouchers.createdAt), desc(vouchers.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.id, createdAt: row.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toVoucherDTO(entry.row)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

export async function getVoucherById(id: string): Promise<VoucherRow> {
  const [row] = await db.select().from(vouchers).where(eq(vouchers.id, id)).limit(1);
  if (!row) throw notFound('Voucher tidak ditemukan.');

  return row;
}

export interface CreateVoucherInput {
  code: string;
  description: string;
  type: VoucherRow['type'];
  value: number;
  maxDiscount: number | null;
  minFare: number;
  quota: number;
  startsAt: Date;
  endsAt: Date;
  isActive: boolean;
}

export async function createVoucher(input: CreateVoucherInput): Promise<VoucherDTO> {
  const code = input.code.trim().toUpperCase();

  const [existing] = await db.select({ id: vouchers.id }).from(vouchers).where(eq(vouchers.code, code)).limit(1);
  if (existing) {
    throw conflict('VOUCHER_CODE_TAKEN', 'Kode voucher ini sudah dipakai.');
  }

  const [row] = await db
    .insert(vouchers)
    .values({
      id: randomUUID(),
      code,
      description: input.description,
      type: input.type,
      value: assertRupiah(input.value),
      maxDiscount: input.maxDiscount === null ? null : assertRupiah(input.maxDiscount),
      minFare: assertRupiah(input.minFare),
      quota: input.quota,
      startsAt: input.startsAt,
      endsAt: input.endsAt,
      isActive: input.isActive,
    })
    .returning();

  return toVoucherDTO(row as VoucherRow);
}

export async function updateVoucher(
  id: string,
  input: Partial<CreateVoucherInput>,
): Promise<{ before: VoucherDTO; after: VoucherDTO }> {
  const current = await getVoucherById(id);

  const [row] = await db
    .update(vouchers)
    .set({
      ...(input.description !== undefined ? { description: input.description } : {}),
      ...(input.value !== undefined ? { value: assertRupiah(input.value) } : {}),
      ...(input.maxDiscount !== undefined
        ? { maxDiscount: input.maxDiscount === null ? null : assertRupiah(input.maxDiscount) }
        : {}),
      ...(input.minFare !== undefined ? { minFare: assertRupiah(input.minFare) } : {}),
      ...(input.quota !== undefined ? { quota: input.quota } : {}),
      ...(input.startsAt !== undefined ? { startsAt: input.startsAt } : {}),
      ...(input.endsAt !== undefined ? { endsAt: input.endsAt } : {}),
      ...(input.isActive !== undefined ? { isActive: input.isActive } : {}),
      updatedAt: new Date(),
    })
    .where(eq(vouchers.id, id))
    .returning();

  return { before: toVoucherDTO(current), after: toVoucherDTO(row as VoucherRow) };
}
