import { randomUUID } from 'node:crypto';

import { and, desc, eq, gte, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import { orders, payments, users, walletLedger, wallets } from '@/db/schema';
import { AppError, businessError, conflict, notFound } from '@/lib/http/errors';
import { assertRupiah } from '@/lib/money';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';

import {
  chargeDriverPlatformFeeForCashOrder,
  creditDriverEarningForPlatformOrder,
} from './driver-wallet.service';
import {
  createOrderPaymentCharge,
  parseGrossAmount,
  planTopUpNotification,
  verifyMidtransSignature,
} from './payment-gateway.service';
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

  // Tunai menagih biaya layanan ke saldo driver; Midtrans tidak — uangnya sudah dipegang
  // platform sejak pembayaran masuk, jadi tidak ada yang perlu ditagih ke driver.
  if (payment.method === 'cash') {
    await chargeDriverPlatformFeeForCashOrder(orderId);
  }

  if (payment.status === 'paid') {
    // Sisi penumpang sudah beres; pastikan sisi driver ikut tuntas (idempoten). Midtrans ikut
    // ke sini karena saldo penumpang tidak pernah didebit untuknya.
    if (payment.method === 'connectpay' || payment.method === 'midtrans') {
      await creditDriverEarningForPlatformOrder(orderId);
    }
    return;
  }

  if (payment.method === 'connectpay' || payment.method === 'midtrans') {
    // ConnectPay mendebit saldo penumpang dulu; Midtrans sudah lunas di gateway, jadi hanya
    // sisi driver yang diselesaikan.
    if (payment.method === 'connectpay') {
      await debitWallet({
        userId: order.customerId,
        amount: payment.amount,
        reason: 'order_payment',
        orderId,
      });
    }

    await creditDriverEarningForPlatformOrder(orderId);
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

export interface OrderPaymentInfo {
  /** Tautan Midtrans yang tersimpan di order, `null` kalau belum pernah dibuat. */
  url: string | null;
  /** `null` = order belum punya baris pembayaran sama sekali. */
  status: 'pending' | 'paid' | 'failed' | 'refunded' | null;
}

/**
 * Link pembayaran + status pembayaran satu order, untuk halaman order.
 *
 * Sengaja **bukan** bagian `OrderDetailDTO`: DTO itu dipakai aplikasi penumpang dan driver, dan
 * tautan ini hanya urusan dashboard. Halaman order memanggilnya sendiri, jadi tautan itu tidak
 * pernah ikut terkirim ke klien mana pun hanya karena ia ada di barisnya.
 */
export async function getOrderPaymentInfo(orderId: string): Promise<OrderPaymentInfo> {
  const [row] = await db
    .select({ url: orders.paymentUrl, status: payments.status })
    .from(orders)
    .leftJoin(payments, eq(payments.orderId, orders.id))
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!row) throw notFound('Order tidak ditemukan.');
  return { url: row.url, status: row.status ?? null };
}

/**
 * Membuat link pembayaran Midtrans untuk satu order lalu menyimpannya di baris order itu.
 *
 * Dijalankan staf dari halaman order. Order yang **sudah selesai atau dibatalkan** ditolak:
 * keduanya sudah punya penyelesaian uangnya sendiri, dan menawarkan tautan bayar di sana hanya
 * membuka peluang penumpang membayar dua kali untuk perjalanan yang sama.
 *
 * Tautannya dibuat ulang dan **menimpa** yang lama setiap kali dipanggil: Snap hanya memberi satu
 * halaman per transaksi, dan menyimpan dua tautan hidup untuk satu order membuat staf mengirim
 * yang sudah kedaluwarsa tanpa sadar.
 *
 * Membuat tautan saja **tidak** menandai order lunas: yang menandainya adalah notifikasi
 * Midtrans lewat `settleOrderFromGatewayNotification`. Ini hanya memberi penumpang halaman
 * bayarnya; status pembayarannya dibaca dari baris `payments` order yang sama.
 */
export async function createOrderPaymentLink(orderId: string): Promise<string> {
  const [order] = await db
    .select({ id: orders.id, total: orders.total, status: orders.status })
    .from(orders)
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!order) throw notFound('Order tidak ditemukan.');

  if (order.status === 'completed' || order.status === 'cancelled') {
    throw businessError(
      'ORDER_PAYMENT_NOT_ALLOWED',
      'Order yang sudah selesai atau dibatalkan tidak perlu link pembayaran.',
    );
  }

  const charge = await createOrderPaymentCharge({ orderId: order.id, amount: order.total });

  const [updated] = await db
    .update(orders)
    .set({ paymentUrl: charge.paymentUrl, updatedAt: new Date() })
    .where(eq(orders.id, order.id))
    .returning({ paymentUrl: orders.paymentUrl });

  if (!updated?.paymentUrl) {
    throw new AppError('INTERNAL_ERROR', 500, 'Link pembayaran gagal disimpan.');
  }

  return updated.paymentUrl;
}

export interface OrderGatewaySettlement {
  outcome: 'credited' | 'already_settled' | 'ignored';
  reason?: string;
  balance?: number;
}

/**
 * Menandai pembayaran sebuah order lunas dari notifikasi Midtrans, dan mengkredit driver.
 *
 * Yang menjaga idempotensinya adalah **klaim baris `payments`** (`pending` → `paid`), sama
 * polanya dengan niat top up: satu pernyataan bersyarat, jadi notifikasi yang dikirim ulang
 * tidak memproses apa pun dua kali.
 *
 * Tiga syarat sebelum uang bergerak, semuanya disengaja:
 *
 * 1. tanda tangan diperiksa — tanpa ini siapa pun bisa mengklaim sudah membayar;
 * 2. ordernya **harus punya `payment_url`** — tanpa syarat ini, notifikasi sah untuk transaksi
 *    lain bisa dipakai menandai order mana pun lunas, karena `order_id`-nya sama-sama milik kita;
 * 3. nominal notifikasi harus sama dengan nominal yang **kita** tagih (`payments.amount`).
 *
 * Setelah lunas, metode ordernya diubah menjadi `midtrans`: uangnya dipegang platform, dan
 * itulah yang dibaca `settleOrderPayment` saat perjalanan selesai supaya saldo penumpang tidak
 * didebit lagi dan driver tidak ditagih biaya layanan.
 *
 * Kredit driver dijalankan **di luar** klaim: kalau percobaan pertama gagal (mis. basis data
 * tersendat di tengah), notifikasi ulang dari gateway tetap bisa menutupnya karena
 * `creditDriverEarningForPlatformOrder` idempoten per `(order_id, trip_earning)`.
 */
export async function settleOrderFromGatewayNotification(input: {
  orderId: string;
  statusCode: string;
  grossAmount: string;
  signatureKey: string;
  transactionStatus: string;
  fraudStatus?: string | undefined;
}): Promise<OrderGatewaySettlement> {
  if (!verifyMidtransSignature(input)) {
    throw new AppError('INVALID_SIGNATURE', 401, 'Tanda tangan notifikasi pembayaran tidak valid.');
  }

  const amount = parseGrossAmount(input.grossAmount);
  if (amount === null) {
    throw businessError(
      'INVALID_NOTIFICATION_AMOUNT',
      'Nominal pada notifikasi pembayaran tidak bisa dibaca.',
    );
  }

  const [order] = await db
    .select({ id: orders.id, driverId: orders.driverId, paymentUrl: orders.paymentUrl })
    .from(orders)
    .where(eq(orders.id, input.orderId))
    .limit(1);

  if (!order) throw notFound('Order untuk notifikasi ini tidak ditemukan.');
  if (!order.paymentUrl) throw notFound('Order ini tidak punya link pembayaran Midtrans.');

  const action = planTopUpNotification({
    transactionStatus: input.transactionStatus,
    fraudStatus: input.fraudStatus,
  });

  // `pending`, `expire`, dan `fail` tidak mengubah apa pun di order: tautan yang kedaluwarsa
  // berarti halamannya mati, bukan perjalanannya gagal — staf tinggal membuat tautan baru.
  if (action.kind !== 'credit') {
    return { outcome: 'ignored', reason: action.kind === 'ignore' ? action.reason : action.kind };
  }

  const [payment] = await db.select().from(payments).where(eq(payments.orderId, order.id)).limit(1);
  if (!payment) throw notFound('Pembayaran untuk order ini tidak ditemukan.');

  // Nominal dipercaya dari tagihan kita, bukan dari notifikasi.
  if (payment.amount !== amount) {
    throw businessError(
      'PAYMENT_AMOUNT_MISMATCH',
      'Nominal notifikasi tidak sama dengan nominal yang ditagih untuk order ini.',
      { expected: payment.amount, received: amount },
    );
  }

  const now = new Date();
  // `method` ikut diubah ke `midtrans`, bukan hanya `status`: `settleOrderPayment`,
  // `driverSettlementPlan`, dan daftar transaksi dashboard semuanya membaca kolom ini. Kalau
  // dibiarkan `cash`/`connectpay`, order yang dibayar lewat Midtrans sebelum dapat driver akan
  // diselesaikan sebagai tunai (driver ditagih biaya layanan) atau ConnectPay (saldo penumpang
  // terpotong dua kali).
  const [claimed] = await db
    .update(payments)
    .set({ status: 'paid', method: 'midtrans', paidAt: now, updatedAt: now })
    .where(and(eq(payments.id, payment.id), eq(payments.status, 'pending')))
    .returning({ id: payments.id });

  if (claimed) {
    await db
      .update(orders)
      .set({ paymentMethod: 'midtrans', updatedAt: now })
      .where(eq(orders.id, order.id));
  }

  // Order yang dibayar sebelum dapat driver tetap lunas; kreditnya menyusul di
  // `settleOrderPayment` saat perjalanan selesai.
  if (!order.driverId) return { outcome: 'credited' };

  const credited = await creditDriverEarningForPlatformOrder(order.id);

  return {
    outcome: claimed ? 'credited' : 'already_settled',
    balance: credited.balance,
  };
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
