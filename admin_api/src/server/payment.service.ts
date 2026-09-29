import { randomUUID } from 'node:crypto';

import { and, desc, eq, gte, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import { orders, payments, users, walletLedger, wallets } from '@/db/schema';
import { businessError, conflict, notFound } from '@/lib/http/errors';
import { assertRupiah } from '@/lib/money';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';

import {
  chargeDriverPlatformFeeForCashOrder,
  creditDriverEarningForConnectPayOrder,
} from './driver-wallet.service';
import { toPaymentDTO, toWalletLedgerDTO, type PaymentDTO, type WalletLedgerDTO } from './dto';
import { cursorCondition } from './paging';

export const WALLET_REASONS = ['topup', 'order_payment', 'refund', 'adjustment'] as const;
export type WalletReason = (typeof WALLET_REASONS)[number];

async function findWallet(userId: string) {
  const [wallet] = await db.select().from(wallets).where(eq(wallets.userId, userId)).limit(1);
  return wallet ?? null;
}

export async function ensureWallet(userId: string) {
  const existing = await findWallet(userId);
  if (existing) return existing;

  const [created] = await db
    .insert(wallets)
    .values({ id: randomUUID(), userId, balance: 0 })
    .onConflictDoNothing({ target: wallets.userId })
    .returning();

  if (created) return created;

  const wallet = await findWallet(userId);
  if (!wallet) throw notFound('Dompet tidak ditemukan.');
  return wallet;
}

export async function getWalletBalance(userId: string): Promise<number> {
  const wallet = await findWallet(userId);
  return wallet?.balance ?? 0;
}

export async function assertSufficientBalance(userId: string, amount: number): Promise<void> {
  const balance = await getWalletBalance(userId);
  if (balance < amount) {
    throw businessError('INSUFFICIENT_BALANCE', 'Saldo ConnectPay tidak cukup untuk order ini.', {
      balance,
      required: amount,
    });
  }
}

interface WalletMutation {
  userId: string;
  amount: number;
  reason: WalletReason;
  orderId?: string | null;
}

/**
 * Perubahan saldo lewat satu jalur: UPDATE bersyarat (atomic) lalu catat ledger.
 * Kalau pencatatan ledger gagal, saldo dikembalikan supaya tidak ada drift.
 */
export async function debitWallet(input: WalletMutation): Promise<void> {
  const wallet = await ensureWallet(input.userId);
  const amount = assertRupiah(input.amount);

  const updated = await db
    .update(wallets)
    .set({ balance: sql`${wallets.balance} - ${amount}`, updatedAt: new Date() })
    .where(and(eq(wallets.id, wallet.id), gte(wallets.balance, amount)))
    .returning({ balance: wallets.balance });

  const row = updated[0];
  if (!row) {
    throw businessError('INSUFFICIENT_BALANCE', 'Saldo ConnectPay tidak cukup untuk transaksi ini.');
  }

  try {
    await db.insert(walletLedger).values({
      id: randomUUID(),
      walletId: wallet.id,
      delta: -amount,
      reason: input.reason,
      refOrderId: input.orderId ?? null,
      balanceAfter: row.balance,
    });
  } catch (error) {
    await db
      .update(wallets)
      .set({ balance: sql`${wallets.balance} + ${amount}`, updatedAt: new Date() })
      .where(eq(wallets.id, wallet.id));
    throw error;
  }
}

export async function creditWallet(input: WalletMutation): Promise<void> {
  const wallet = await ensureWallet(input.userId);
  const amount = assertRupiah(input.amount);

  const updated = await db
    .update(wallets)
    .set({ balance: sql`${wallets.balance} + ${amount}`, updatedAt: new Date() })
    .where(eq(wallets.id, wallet.id))
    .returning({ balance: wallets.balance });

  const row = updated[0];
  if (!row) throw notFound('Dompet tidak ditemukan.');

  await db.insert(walletLedger).values({
    id: randomUUID(),
    walletId: wallet.id,
    delta: amount,
    reason: input.reason,
    refOrderId: input.orderId ?? null,
    balanceAfter: row.balance,
  });
}

export async function createPaymentForOrder(input: {
  orderId: string;
  method: string;
  amount: number;
}): Promise<void> {
  await db.insert(payments).values({
    id: randomUUID(),
    orderId: input.orderId,
    method: input.method,
    amount: assertRupiah(input.amount),
    status: 'pending',
  });
}

/**
 * Order selesai: **kedua sisi** uang diselesaikan di sini.
 *
 * - **ConnectPay**: saldo penumpang didebit (baru di sini, bukan saat order dibuat),
 *   lalu penghasilan driver `total − biaya layanan` dikreditkan ke saldo driver.
 * - **Tunai**: penumpang membayar langsung ke driver, jadi yang ditagih ke driver adalah
 *   biaya layanan platform. Penagihan utamanya sudah dicek **sebelum** status diubah ke
 *   `completed` (lihat `completeOrderByDriver` di order.service) supaya saldo kurang bisa
 *   ditolak tanpa meninggalkan order selesai yang uangnya menggantung; panggilan di sini
 *   membuat jalur lain tetap benar.
 *
 * Kedua mutasi driver idempoten (satu baris ledger per `(order, reason)`), jadi
 * pemanggilan ulang — termasuk untuk order yang sudah `paid` — tidak menggandakan uang.
 */
export async function settleOrderPayment(orderId: string): Promise<void> {
  const [payment] = await db.select().from(payments).where(eq(payments.orderId, orderId)).limit(1);
  if (!payment) throw notFound('Pembayaran untuk order ini tidak ditemukan.');

  const [order] = await db
    .select({ customerId: orders.customerId })
    .from(orders)
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!order) throw notFound('Order tidak ditemukan.');

  if (payment.method === 'cash') {
    await chargeDriverPlatformFeeForCashOrder(orderId);
  }

  if (payment.status === 'paid') {
    // Sisi penumpang sudah beres; pastikan sisi driver ikut tuntas (idempoten).
    if (payment.method === 'connectpay') await creditDriverEarningForConnectPayOrder(orderId);
    return;
  }

  if (payment.method === 'connectpay') {
    await debitWallet({
      userId: order.customerId,
      amount: payment.amount,
      reason: 'order_payment',
      orderId,
    });

    await creditDriverEarningForConnectPayOrder(orderId);
  }

  await db
    .update(payments)
    .set({ status: 'paid', paidAt: new Date(), updatedAt: new Date() })
    .where(eq(payments.id, payment.id));
}

export async function failOrderPayment(orderId: string): Promise<void> {
  await db
    .update(payments)
    .set({ status: 'failed', updatedAt: new Date() })
    .where(and(eq(payments.orderId, orderId), eq(payments.status, 'pending')));
}

export interface PaymentFilters {
  cursor?: string | undefined;
  limit?: string | number | undefined;
  status?: PaymentDTO['status'] | undefined;
  method?: string | undefined;
}

export async function listPayments(
  filters: PaymentFilters,
): Promise<{ items: PaymentDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(filters.limit);
  const cursor = filters.cursor ? decodeCursor(filters.cursor) : null;

  const conditions: SQL[] = [];
  const cursorWhere = cursorCondition(payments.createdAt, payments.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);
  if (filters.status) conditions.push(eq(payments.status, filters.status));
  if (filters.method) conditions.push(eq(payments.method, filters.method));

  const rows = await db
    .select({ payment: payments, orderCode: orders.code })
    .from(payments)
    .innerJoin(orders, eq(orders.id, payments.orderId))
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(desc(payments.createdAt), desc(payments.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.payment.id, createdAt: row.payment.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toPaymentDTO(entry.row.payment, entry.row.orderCode)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

export async function getPaymentById(id: string) {
  const [row] = await db.select().from(payments).where(eq(payments.id, id)).limit(1);
  if (!row) throw notFound('Transaksi tidak ditemukan.');

  return row;
}

export interface RefundInput {
  paymentId: string;
  amount: number | null;
  reason: string;
  staffUserId: string;
}

/**
 * Refund manual: hanya role dengan izin refund:approve (finance/admin) yang boleh
 * mengeksekusi, jadi "berjenjang" diterapkan sebagai izin, bukan tabel approval terpisah.
 */
export async function refundPayment(input: RefundInput): Promise<{ before: PaymentDTO; after: PaymentDTO }> {
  const payment = await getPaymentById(input.paymentId);

  if (payment.status !== 'paid') {
    throw conflict('REFUND_NOT_ALLOWED', 'Hanya transaksi berstatus dibayar yang bisa direfund.');
  }

  const amount = assertRupiah(input.amount ?? payment.amount);
  if (amount <= 0 || amount > payment.amount) {
    throw businessError('REFUND_AMOUNT_INVALID', 'Nominal refund harus antara 1 dan nilai transaksi.');
  }

  const [order] = await db
    .select({ id: orders.id, customerId: orders.customerId, code: orders.code })
    .from(orders)
    .where(eq(orders.id, payment.orderId))
    .limit(1);

  const before = toPaymentDTO(payment, order?.code ?? null);

  if (payment.method === 'connectpay' && order) {
    await creditWallet({
      userId: order.customerId,
      amount,
      reason: 'refund',
      orderId: order.id,
    });
  }

  const [updated] = await db
    .update(payments)
    .set({
      status: 'refunded',
      refundAmount: amount,
      refundReason: input.reason,
      refundedAt: new Date(),
      refundApprovedBy: input.staffUserId,
      updatedAt: new Date(),
    })
    .where(eq(payments.id, payment.id))
    .returning();

  if (!updated) throw notFound('Transaksi tidak ditemukan.');

  return { before, after: toPaymentDTO(updated, order?.code ?? null) };
}

export async function listWalletLedger(input: {
  userId: string;
  cursor?: string | undefined;
  limit?: string | number | undefined;
}): Promise<{ items: WalletLedgerDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(input.limit);
  const cursor = input.cursor ? decodeCursor(input.cursor) : null;
  const wallet = await ensureWallet(input.userId);

  const conditions: SQL[] = [eq(walletLedger.walletId, wallet.id)];
  const cursorWhere = cursorCondition(walletLedger.createdAt, walletLedger.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);

  const rows = await db
    .select()
    .from(walletLedger)
    .where(and(...conditions))
    .orderBy(desc(walletLedger.createdAt), desc(walletLedger.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.id, createdAt: row.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toWalletLedgerDTO(entry.row)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

export interface WalletIntegrityProblem {
  wallet_id: string;
  user_id: string;
  name: string;
  balance: number;
  ledger_sum: number;
  difference: number;
}

/** Dipakai scripts/check-wallet-integrity.ts dan test integrasi. */
export async function findWalletIntegrityProblems(): Promise<WalletIntegrityProblem[]> {
  const rows = await db
    .select({
      walletId: wallets.id,
      userId: wallets.userId,
      name: users.name,
      balance: wallets.balance,
      ledgerSum: sql<number>`COALESCE((SELECT SUM(${walletLedger.delta}) FROM ${walletLedger} WHERE ${walletLedger.walletId} = ${wallets.id}), 0)::bigint`,
    })
    .from(wallets)
    .innerJoin(users, eq(users.id, wallets.userId));

  return rows
    .map((row) => ({
      wallet_id: row.walletId,
      user_id: row.userId,
      name: row.name,
      balance: Number(row.balance),
      ledger_sum: Number(row.ledgerSum),
      difference: Number(row.balance) - Number(row.ledgerSum),
    }))
    .filter((row) => row.difference !== 0);
}
