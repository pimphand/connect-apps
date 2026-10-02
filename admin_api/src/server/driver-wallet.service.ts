import { randomUUID } from 'node:crypto';

import { and, desc, eq, gte, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { driverLedger, driverWallets, orders, payments } from '@/db/schema';
import { businessError, notFound } from '@/lib/http/errors';
import { assertRupiah } from '@/lib/money';
import { buildPage, clampLimit, type Cursor } from '@/lib/pagination';
import type { DriverLedgerEntryDTO } from '@/types/driver-money';
import type { ServiceType } from '@/types/orders';

import { getActiveFareConfig } from './fare.service';
import { cursorCondition } from './paging';

export const DRIVER_LEDGER_REASONS = [
  'trip_earning',
  'platform_fee',
  'topup',
  'adjustment',
] as const;
export type DriverLedgerReason = (typeof DRIVER_LEDGER_REASONS)[number];

export interface DriverWalletSummary {
  driver_id: string;
  balance: number;
}

export async function findDriverWallet(driverId: string) {
  const [wallet] = await db
    .select()
    .from(driverWallets)
    .where(eq(driverWallets.driverId, driverId))
    .limit(1);
  return wallet ?? null;
}

/** Dompet dibuat malas saat pertama dibutuhkan (pola yang sama dengan dompet penumpang). */
export async function ensureDriverWallet(driverId: string) {
  const existing = await findDriverWallet(driverId);
  if (existing) return existing;

  const [created] = await db
    .insert(driverWallets)
    .values({ id: randomUUID(), driverId, balance: 0 })
    .onConflictDoNothing({ target: driverWallets.driverId })
    .returning();

  if (created) return created;

  const wallet = await findDriverWallet(driverId);
  if (!wallet) throw notFound('Dompet driver tidak ditemukan.');
  return wallet;
}

export async function getDriverBalance(driverId: string): Promise<number> {
  const wallet = await findDriverWallet(driverId);
  return wallet?.balance ?? 0;
}

export async function getDriverWalletSummary(driverId: string): Promise<DriverWalletSummary> {
  return { driver_id: driverId, balance: await getDriverBalance(driverId) };
}

export interface DriverMutation {
  driverId: string;
  /** Positif = saldo bertambah, negatif = berkurang. */
  delta: number;
  reason: DriverLedgerReason;
  /** Kalau diisi, mutasi ini idempoten: satu order hanya sekali per `reason`. */
  orderId?: string | null;
}

export interface DriverMutationResult {
  /** false = mutasi sudah pernah diterapkan untuk (order, reason) ini — bukan error. */
  applied: boolean;
  balance: number;
}

/**
 * Satu-satunya jalur perubahan saldo driver.
 *
 * Urutannya penting dan dikerjakan dalam satu transaksi:
 * 1. **klaim baris ledger** (`INSERT … ON CONFLICT DO NOTHING`) — kalau (order, reason)
 *    sudah ada, berarti penyelesaian ini sudah pernah jalan: keluar tanpa menyentuh saldo;
 * 2. update saldo secara atomik; saldo **tidak boleh minus** (aturan produk: driver
 *    harus top up dulu sebelum menanggung biaya layanan);
 * 3. isi `balance_after` pada baris ledger yang sudah diklaim.
 *
 * Langkah 1 sebelum langkah 2 adalah yang membuat retry/tombol dobel/race dua request
 * tidak pernah memotong saldo dua kali — bahkan sebelum saldo disentuh.
 */
export async function applyDriverMutation(input: DriverMutation): Promise<DriverMutationResult> {
  const delta = input.delta;
  const wallet = await ensureDriverWallet(input.driverId);

  if (delta === 0) return { applied: false, balance: wallet.balance };

  const ledgerId = randomUUID();
  const now = new Date();

  return db.transaction(async (tx) => {
    const claimed = await tx
      .insert(driverLedger)
      .values({
        id: ledgerId,
        driverWalletId: wallet.id,
        delta,
        reason: input.reason,
        refOrderId: input.orderId ?? null,
        balanceAfter: 0,
      })
      .onConflictDoNothing({ target: [driverLedger.refOrderId, driverLedger.reason] })
      .returning({ id: driverLedger.id });

    if (claimed.length === 0) {
      return { applied: false, balance: wallet.balance };
    }

    const updated = await tx
      .update(driverWallets)
      .set({
        balance: sql`${driverWallets.balance} + ${delta}`,
        updatedAt: now,
      })
      // Syarat saldo cukup hanya berlaku untuk pengurangan; penambahan selalu boleh.
      .where(
        and(
          eq(driverWallets.id, wallet.id),
          delta < 0 ? gte(driverWallets.balance, -delta) : undefined,
        ),
      )
      .returning({ balance: driverWallets.balance });

    const row = updated[0];
    if (!row) {
      throw businessError(
        'DRIVER_BALANCE_INSUFFICIENT',
        'Saldo driver tidak cukup untuk biaya layanan. Top up dulu sebelum menyelesaikan perjalanan tunai.',
        { balance: wallet.balance, required: -delta },
      );
    }

    await tx
      .update(driverLedger)
      .set({ balanceAfter: row.balance })
      .where(eq(driverLedger.id, ledgerId));

    return { applied: true, balance: row.balance };
  });
}

/** Top up manual dari dashboard (mis. supaya driver bisa menanggung biaya layanan tunai). */
export async function topUpDriverWallet(input: {
  driverId: string;
  amount: number;
}): Promise<DriverWalletSummary> {
  const amount = assertRupiah(input.amount);
  if (amount <= 0) {
    throw businessError('INVALID_AMOUNT', 'Nominal top up harus lebih dari nol.');
  }

  await applyDriverMutation({ driverId: input.driverId, delta: amount, reason: 'topup' });

  return getDriverWalletSummary(input.driverId);
}

export interface DriverSettlementOutcome {
  applied: boolean;
  amount: number;
  balance: number;
}

/**
 * Aturan uang driver dalam satu tempat, sebagai fungsi murni.
 *
 * - **ConnectPay / Midtrans** — platform (Connect) memegang uang penumpang: saldo di dalam
 *   aplikasi untuk ConnectPay, atau uang yang benar-benar sudah masuk lewat gateway untuk
 *   Midtrans. Keduanya membuat driver menerima penghasilan `total dibayar − biaya layanan`
 *   dan tidak ditagih apa pun.
 * - **Tunai** — uangnya sudah di tangan driver, jadi biaya layanan justru **ditagih ke
 *   saldo driver** dan driver tidak menerima kredit.
 *
 * Dipisah dari database supaya aturannya bisa diuji langsung (lihat
 * tests/unit/driver-wallet.test.ts) — inilah satu-satunya sumber angka settlement,
 * dipakai baik oleh perhitungan sesungguhnya maupun pratinjau di halaman simulasi.
 */
export function driverSettlementPlan(input: {
  paymentMethod: string;
  platformFee: number;
  paidAmount: number;
}): DriverSettlementPlan {
  const fee = Math.max(input.platformFee, 0);

  // Satu daftar, bukan dua percabangan yang sama: nilai apa pun yang berarti "platform yang
  // memegang uang" harus ikut aturan yang sama, dan menambahkannya di sini otomatis benar.
  if (input.paymentMethod === 'connectpay' || input.paymentMethod === 'midtrans') {
    return {
      payment_method: input.paymentMethod,
      earning: Math.max(input.paidAmount - fee, 0),
      charge: 0,
    };
  }

  return { payment_method: input.paymentMethod, earning: 0, charge: fee };
}

export interface DriverSettlementPlan {
  payment_method: string;
  /** Nilai yang dikreditkan ke saldo driver (`trip_earning`). */
  earning: number;
  /** Nilai yang didebit dari saldo driver (`platform_fee`). */
  charge: number;
}

/**
 * Order **tunai**: penumpang membayar langsung ke driver, jadi yang perlu ditagih ke
 * driver adalah biaya layanan platform. Saldo kurang → `DRIVER_BALANCE_INSUFFICIENT`
 * (dicek sebelum order diubah ke `completed`, lihat `completeOrderByDriver`).
 */
export async function chargeDriverPlatformFeeForCashOrder(
  orderId: string,
): Promise<DriverSettlementOutcome> {
  const order = await loadSettlementContext(orderId);
  const plan = driverSettlementPlan(order);

  if (plan.charge === 0) {
    return { applied: false, amount: 0, balance: await getDriverBalance(order.driverId) };
  }

  const result = await applyDriverMutation({
    driverId: order.driverId,
    delta: -plan.charge,
    reason: 'platform_fee',
    orderId,
  });

  return { applied: result.applied, amount: plan.charge, balance: result.balance };
}

/**
 * Order yang uangnya dipegang platform — **ConnectPay** maupun **Midtrans**: penghasilan driver
 * dikreditkan `total − biaya layanan`.
 *
 * Idempoten per `(order_id, trip_earning)`, jadi pemanggilan kedua (mis. kredit saat pembayaran
 * gateway masuk lalu penyelesaian saat order selesai) tidak menggandakan uang.
 */
export async function creditDriverEarningForPlatformOrder(
  orderId: string,
): Promise<DriverSettlementOutcome> {
  const order = await loadSettlementContext(orderId);
  const plan = driverSettlementPlan(order);

  if (plan.earning === 0) {
    return { applied: false, amount: 0, balance: await getDriverBalance(order.driverId) };
  }

  const result = await applyDriverMutation({
    driverId: order.driverId,
    delta: plan.earning,
    reason: 'trip_earning',
    orderId,
  });

  return { applied: result.applied, amount: plan.earning, balance: result.balance };
}

/** Perkiraan yang sama dengan penyelesaian, dipakai UI simulasi sebelum tombol selesai ditekan. */
export async function previewDriverSettlement(orderId: string): Promise<{
  payment_method: string;
  platform_fee: number;
  paid_amount: number;
  driver_earning: number;
  driver_charge: number;
  driver_balance: number;
  driver_balance_after: number;
  sufficient: boolean;
}> {
  const order = await loadSettlementContext(orderId);
  const balance = await getDriverBalance(order.driverId);
  const plan = driverSettlementPlan(order);

  return {
    payment_method: order.paymentMethod,
    platform_fee: order.platformFee,
    paid_amount: order.paidAmount,
    driver_earning: plan.earning,
    driver_charge: plan.charge,
    driver_balance: balance,
    driver_balance_after: balance + plan.earning - plan.charge,
    sufficient: plan.charge === 0 || balance >= plan.charge,
  };
}

/**
 * Biaya layanan platform untuk sebuah order.
 *
 * Biaya ini **tidak disimpan** di baris order (kolom `orders` hanya memuat `fare`,
 * `discount`, `total`); ia hidup di konfigurasi tarif. Karena itu diambil dari konfigurasi
 * yang berlaku **pada saat order dibuat** — dengan begitu angkanya persis sama dengan yang
 * dipakai saat menghitung tarif order itu, bahkan setelah tarif diubah staf. Kalau
 * konfigurasinya hilang, penyelesaian lebih baik gagal terang-terangan daripada menebak
 * angka uang.
 */
export async function platformFeeForOrder(input: {
  serviceType: string;
  createdAt: Date;
}): Promise<number> {
  const config = await getActiveFareConfig(input.serviceType as ServiceType, input.createdAt);
  return Math.max(config.rules.platformFee, 0);
}

async function loadSettlementContext(orderId: string): Promise<{
  driverId: string;
  platformFee: number;
  paymentMethod: string;
  paidAmount: number;
}> {
  const [row] = await db
    .select({
      driverId: orders.driverId,
      serviceType: orders.serviceType,
      createdAt: orders.createdAt,
      paymentMethod: orders.paymentMethod,
      total: orders.total,
      paymentAmount: payments.amount,
    })
    .from(orders)
    .leftJoin(payments, eq(payments.orderId, orders.id))
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!row) throw notFound('Order tidak ditemukan.');
  if (!row.driverId) {
    throw businessError(
      'ORDER_HAS_NO_DRIVER',
      'Order ini belum punya driver, penyelesaian uang belum bisa dihitung.',
    );
  }

  return {
    driverId: row.driverId,
    platformFee: await platformFeeForOrder({
      serviceType: row.serviceType,
      createdAt: row.createdAt,
    }),
    paymentMethod: row.paymentMethod,
    // Nominal yang dibayar penumpang = `payments.amount`; jatuh ke `orders.total` bila
    // baris pembayaran belum ada (order lama).
    paidAmount: row.paymentAmount ?? row.total,
  };
}

export type { DriverLedgerEntryDTO };

/**
 * Mutasi saldo driver, terbaru dulu, dengan halaman berbasis cursor.
 *
 * Kurang dari satu halaman bukan "tidak ada mutasi": dompet yang belum pernah dipakai memang
 * belum punya baris, dan itu keadaan normal (bukan error).
 */
export async function listDriverLedger(input: {
  driverId: string;
  limit?: number;
  cursor?: Cursor | null;
}): Promise<{ items: DriverLedgerEntryDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(input.limit ?? 20);
  const wallet = await findDriverWallet(input.driverId);
  if (!wallet) return { items: [], hasMore: false, nextCursor: null };

  const rows = await db
    .select()
    .from(driverLedger)
    .where(
      and(
        eq(driverLedger.driverWalletId, wallet.id),
        cursorCondition(driverLedger.createdAt, driverLedger.id, input.cursor ?? null),
      ),
    )
    .orderBy(desc(driverLedger.createdAt), desc(driverLedger.id))
    // Satu baris ekstra: itulah cara tahu masih ada halaman berikutnya tanpa COUNT.
    .limit(limit + 1);

  const page = buildPage(rows, limit);

  return {
    items: page.items.map((row) => ({
      id: row.id,
      delta: row.delta,
      reason: row.reason,
      ref_order_id: row.refOrderId,
      balance_after: row.balanceAfter,
      created_at: row.createdAt.toISOString(),
    })),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

/**
 * Nilai penyelesaian yang **sudah tercatat** untuk satu order (dibaca dari ledger).
 * Dipakai ringkasan uang setelah perjalanan selesai: setelah settlement, angka benar
 * diambil dari ledger — bukan dihitung ulang, supaya tidak pernah dihitung dua kali.
 */
export async function driverSettlementForOrder(orderId: string): Promise<{
  earning: number;
  charge: number;
}> {
  const rows = await db
    .select({ reason: driverLedger.reason, delta: driverLedger.delta })
    .from(driverLedger)
    .where(eq(driverLedger.refOrderId, orderId));

  let earning = 0;
  let charge = 0;

  for (const row of rows) {
    if (row.reason === 'trip_earning') earning += row.delta;
    if (row.reason === 'platform_fee') charge += -row.delta;
  }

  return { earning, charge };
}
