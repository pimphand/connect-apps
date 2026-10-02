import { and, desc, eq, gt, isNull, or, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import { customerTopupIntents, users, wallets } from '@/db/schema';
import { AppError, businessError, notFound } from '@/lib/http/errors';
import { assertRupiah, formatRupiah } from '@/lib/money';
import { buildPage, clampLimit, decodeCursor, type Cursor } from '@/lib/pagination';
import {
  CUSTOMER_TOPUP_MAX_AMOUNT,
  CUSTOMER_TOPUP_MIN_AMOUNT,
  isCustomerTopupStatus,
  type CustomerTopUpAdminDTO,
  type CustomerTopUpIntentDTO,
  type CustomerTopupStatus,
  type CustomerWalletDTO,
} from '@/types/customer-money';

import { cursorCondition } from './paging';
import { notifyCustomerTopUpCredited } from './push.service';
import {
  createTopUpCharge,
  fetchTransactionStatus,
  MIDTRANS_PROVIDER,
  parseGrossAmount,
  paymentGatewayConfigured,
  planTopUpNotification,
  verifyMidtransSignature,
} from './payment-gateway.service';
import { creditWallet, ensureWallet, getWalletBalance } from './payment.service';

type TopUpIntentRow = typeof customerTopupIntents.$inferSelect;

/**
 * Top up saldo penumpang: saldo, niat top up, dan penyelesaiannya dari notifikasi gateway.
 *
 * Aturan uangnya **tidak** di sini — penambahan saldo tetap lewat `creditWallet` di
 * `payment.service.ts`, jalur yang sama dengan top up saldo lain. Modul ini hanya menambahkan
 * satu hal yang tidak dimiliki jalur itu: sebuah niat top up yang harus diklaim sebelum saldo
 * disentuh (lihat `settleCustomerTopUpFromNotification`).
 */

function toCustomerTopUpIntentDTO(row: TopUpIntentRow, now = new Date()): CustomerTopUpIntentDTO {
  const expired = row.status === 'pending' && row.expiresAt !== null && row.expiresAt <= now;

  return {
    id: row.id,
    amount: row.amount,
    // Kedaluwarsa dilihat dari waktu, bukan hanya dari status: kalau pengguna membuka layarnya
    // lagi setelah halaman pembayaran mati, tidak ada gunanya menawarkan halaman itu lagi.
    // Barisnya sengaja tetap `pending` di database — notifikasi yang datang terlambat tetap
    // harus bisa menambah saldo, karena uangnya benar-benar sudah dibayar.
    status: expired ? 'expired' : isCustomerTopupStatus(row.status) ? row.status : 'pending',
    provider: row.provider,
    payment_url: expired ? null : row.paymentUrl,
    expires_at: row.expiresAt?.toISOString() ?? null,
    paid_at: row.paidAt?.toISOString() ?? null,
    created_at: row.createdAt.toISOString(),
  };
}

/** Saldo + aturan top up yang berlaku. */
export async function getCustomerWallet(userId: string): Promise<CustomerWalletDTO> {
  return {
    user_id: userId,
    balance: await getWalletBalance(userId),
    currency: 'IDR',
    topup: {
      available: paymentGatewayConfigured(),
      min_amount: CUSTOMER_TOPUP_MIN_AMOUNT,
      max_amount: CUSTOMER_TOPUP_MAX_AMOUNT,
    },
  };
}

function assertTopUpAmount(amount: number): number {
  const value = assertRupiah(amount);

  if (value < CUSTOMER_TOPUP_MIN_AMOUNT || value > CUSTOMER_TOPUP_MAX_AMOUNT) {
    throw businessError(
      'TOPUP_AMOUNT_OUT_OF_RANGE',
      `Nominal top up harus antara ${formatRupiah(CUSTOMER_TOPUP_MIN_AMOUNT)} dan ${formatRupiah(CUSTOMER_TOPUP_MAX_AMOUNT)}.`,
      { min_amount: CUSTOMER_TOPUP_MIN_AMOUNT, max_amount: CUSTOMER_TOPUP_MAX_AMOUNT },
    );
  }

  return value;
}

/**
 * Niat top up yang masih menunggu pembayaran dan belum kedaluwarsa, atau `null`.
 *
 * Definisi "masih menunggu" di sini sengaja menyertakan jam, bukan hanya status: baris yang
 * sudah lewat `expires_at` tetap `pending` di database (notifikasi terlambat harus tetap bisa
 * masuk, lihat `toCustomerTopUpIntentDTO`), tetapi bagi pengguna tagihan itu sudah mati — jadi
 * ia tidak boleh ikut memblokir tagihan baru.
 *
 * Dipakai di dua tempat: saat aplikasi membuka layar isi saldo (supaya yang tampil adalah
 * tagihan yang sudah ada) dan sebelum membuat tagihan baru. Keduanya memakai definisi ini,
 * sehingga "yang ditampilkan" dan "yang diblokir" tidak pernah berbeda tafsir.
 */
export async function getActiveCustomerTopUp(
  userId: string,
  now: Date = new Date(),
): Promise<CustomerTopUpIntentDTO | null> {
  const [row] = await db
    .select()
    .from(customerTopupIntents)
    .where(
      and(
        eq(customerTopupIntents.userId, userId),
        eq(customerTopupIntents.status, 'pending'),
        or(isNull(customerTopupIntents.expiresAt), gt(customerTopupIntents.expiresAt, now)),
      ),
    )
    .orderBy(desc(customerTopupIntents.createdAt), desc(customerTopupIntents.id))
    .limit(1);

  return row ? toCustomerTopUpIntentDTO(row, now) : null;
}

/**
 * Membuat niat top up dan halaman pembayarannya.
 *
 * Urutannya sengaja "baris dulu, tagihan kemudian": kalau pembuatan tagihan gagal, yang
 * tertinggal adalah satu baris `failed` yang bisa ditelusuri — bukan tagihan di gateway tanpa
 * baris yang mencatatnya. Dompetnya juga dipastikan ada sejak sekarang supaya notifikasi
 * pertama tidak gagal hanya karena penumpang belum pernah memakai saldonya.
 *
 * Satu tagihan berjalan per pengguna: kalau masih ada niat yang menunggu, yang dikembalikan
 * adalah niat itu — bukan tagihan kedua dengan nominal yang berbeda. Dua tagihan berjalan untuk
 * satu maksud membuat pengguna bisa membayar dua kali, dan tidak ada yang tahu mana yang harus
 * dipakai.
 */
export async function createCustomerTopUp(input: {
  userId: string;
  amount: number;
}): Promise<CustomerTopUpIntentDTO> {
  const amount = assertTopUpAmount(input.amount);

  const active = await getActiveCustomerTopUp(input.userId);
  if (active) {
    throw businessError(
      'TOPUP_ALREADY_PENDING',
      `Masih ada isi saldo ${formatRupiah(active.amount)} yang menunggu pembayaran.`,
      { intent: active },
    );
  }

  await ensureWallet(input.userId);

  const [intent] = await db
    .insert(customerTopupIntents)
    .values({ userId: input.userId, amount, provider: MIDTRANS_PROVIDER })
    .returning();

  if (!intent) throw new AppError('INTERNAL_ERROR', 500, 'Niat top up gagal disimpan.');

  try {
    const charge = await createTopUpCharge({ orderId: intent.id, amount });

    const [charged] = await db
      .update(customerTopupIntents)
      .set({
        providerRef: charge.providerRef,
        paymentUrl: charge.paymentUrl,
        expiresAt: charge.expiresAt,
        updatedAt: new Date(),
      })
      .where(eq(customerTopupIntents.id, intent.id))
      .returning();

    return toCustomerTopUpIntentDTO(charged ?? intent);
  } catch (error) {
    await db
      .update(customerTopupIntents)
      .set({ status: 'failed', updatedAt: new Date() })
      .where(eq(customerTopupIntents.id, intent.id));

    throw error;
  }
}

/** Satu niat top up milik penumpang pemanggil — idnya tidak boleh bisa dibaca pengguna lain. */
export async function getCustomerTopUp(input: {
  userId: string;
  id: string;
}): Promise<CustomerTopUpIntentDTO> {
  const [row] = await db
    .select()
    .from(customerTopupIntents)
    .where(
      and(eq(customerTopupIntents.id, input.id), eq(customerTopupIntents.userId, input.userId)),
    )
    .limit(1);

  if (!row) throw notFound('Top up tidak ditemukan.');
  return toCustomerTopUpIntentDTO(row);
}

/**
 * Riwayat isi saldo milik penumpang pemanggil, terbaru dulu.
 *
 * Hanya niat top up — bukan seluruh mutasi saldo. Yang ditanyakan layar riwayat adalah
 * "isi saldo saya yang mana yang sudah masuk?", dan pertanyaan itu dijawab oleh baris-baris
 * ini; pembayaran perjalanan punya tempatnya sendiri di riwayat order. Semua baris difilter
 * `userId`, jadi riwayat penumpang lain tidak pernah ikut.
 */
export async function listCustomerTopUps(input: {
  userId: string;
  limit?: number | undefined;
  cursor?: string | null;
}): Promise<{ items: CustomerTopUpIntentDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(input.limit ?? 20);
  const cursor: Cursor | null = input.cursor ? decodeCursor(input.cursor) : null;

  const conditions: SQL[] = [eq(customerTopupIntents.userId, input.userId)];
  const cursorWhere = cursorCondition(
    customerTopupIntents.createdAt,
    customerTopupIntents.id,
    cursor,
  );
  if (cursorWhere) conditions.push(cursorWhere);

  const rows = await db
    .select()
    .from(customerTopupIntents)
    .where(and(...conditions))
    .orderBy(desc(customerTopupIntents.createdAt), desc(customerTopupIntents.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.id, createdAt: row.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toCustomerTopUpIntentDTO(entry.row)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

export interface CustomerTopUpSettlement {
  outcome: 'credited' | 'already_settled' | 'expired' | 'failed' | 'ignored';
  reason?: string;
  balance?: number;
}

/**
 * Menyelesaikan satu notifikasi pembayaran.
 *
 * Idempotensinya dari **klaim baris niat**, bukan dari ledger: `wallet_ledger` penumpang tidak
 * punya indeks unik per `(order, reason)`. Karena itu urutannya:
 *
 * 1. periksa tanda tangan — tanpa ini siapa pun bisa mengklaim sudah membayar;
 * 2. cocokkan nominal notifikasi dengan nominal yang **kita** tagih;
 * 3. klaim `pending` → `paid` (satu pernyataan bersyarat: hanya satu pemanggil yang berhasil);
 * 4. baru sesudah itu saldo ditambah.
 *
 * Jalur gagalnya juga disengaja: kalau penambahan saldo melempar (transaksinya rollback, jadi
 * tidak ada yang tercatat), niatnya dikembalikan ke `pending` supaya notifikasi ulang dari
 * gateway bisa memprosesnya lagi. Yang tidak boleh terjadi adalah sebaliknya — saldo bertambah
 * dua kali — dan itu tertutup karena setiap sukses meninggalkan status `paid` yang tidak bisa
 * diklaim lagi.
 */
export async function settleCustomerTopUpFromNotification(input: {
  orderId: string;
  statusCode: string;
  grossAmount: string;
  signatureKey: string;
  transactionStatus: string;
  fraudStatus?: string | undefined;
}): Promise<CustomerTopUpSettlement> {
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

  const [intent] = await db
    .select()
    .from(customerTopupIntents)
    .where(eq(customerTopupIntents.id, input.orderId))
    .limit(1);

  if (!intent) throw notFound('Niat top up untuk notifikasi ini tidak ditemukan.');

  // Nominal dipercaya dari tagihan kita, bukan dari notifikasi: selisih sekecil apa pun berarti
  // ada yang tidak sinkron dan saldo tidak boleh ditebak-tebak.
  if (intent.amount !== amount) {
    throw businessError(
      'TOPUP_AMOUNT_MISMATCH',
      'Nominal notifikasi tidak sama dengan nominal top up yang ditagih.',
      { expected: intent.amount, received: amount },
    );
  }

  const action = planTopUpNotification({
    transactionStatus: input.transactionStatus,
    fraudStatus: input.fraudStatus,
  });

  if (action.kind === 'ignore') {
    return { outcome: 'ignored', reason: action.reason };
  }

  if (action.kind === 'expire') {
    const claimed = await claimIntent(intent.id, 'expired');
    return { outcome: claimed ? 'expired' : 'already_settled' };
  }

  if (action.kind === 'fail') {
    const claimed = await claimIntent(intent.id, 'failed');
    return claimed
      ? { outcome: 'failed', reason: action.reason }
      : { outcome: 'already_settled', reason: action.reason };
  }

  const now = new Date();
  const [claimed] = await db
    .update(customerTopupIntents)
    .set({ status: 'paid', paidAt: now, updatedAt: now })
    .where(
      and(eq(customerTopupIntents.id, intent.id), eq(customerTopupIntents.status, 'pending')),
    )
    .returning({ id: customerTopupIntents.id });

  if (!claimed) return { outcome: 'already_settled' };

  let balance: number;

  try {
    await creditWallet({ userId: intent.userId, amount: intent.amount, reason: 'topup' });
    balance = await getWalletBalance(intent.userId);
  } catch (error) {
    await db
      .update(customerTopupIntents)
      .set({ status: 'pending', paidAt: null, updatedAt: new Date() })
      .where(
        and(eq(customerTopupIntents.id, intent.id), eq(customerTopupIntents.status, 'paid')),
      );

    throw error;
  }

  // Kabar ke aplikasi dikirim di luar blok rollback: kegagalan push tidak boleh memutar balik
  // saldo yang sudah bertambah. Best-effort — lihat `notifyCustomerTopUpCredited`.
  await notifyCustomerTopUpCredited({
    userId: intent.userId,
    amount: intent.amount,
    balance,
  });

  return { outcome: 'credited', balance };
}

/** Satu baris niat top up + identitas penumpangnya, untuk dashboard staf. */
function toCustomerTopUpAdminDTO(
  row: TopUpIntentRow,
  customer: { name: string; phone: string; balance: number },
  now = new Date(),
): CustomerTopUpAdminDTO {
  return {
    ...toCustomerTopUpIntentDTO(row, now),
    user_id: row.userId,
    customer_name: customer.name,
    customer_phone: customer.phone,
    provider_ref: row.providerRef,
    // Dompet yang belum pernah dipakai memang belum punya baris — saldonya nol, bukan galat.
    customer_balance: customer.balance,
  };
}

/**
 * Jumlah niat top up penumpang yang masih menunggu pembayaran. Dipakai penanda sidebar
 * bersama antrean driver supaya staf melihat seluruh antrean yang butuh tindakan.
 *
 * Baris yang sudah lewat `expires_at` sengaja **tidak** dihitung — sama dengan
 * `countPendingDriverTopUps` — supaya angkanya cocok dengan daftar yang menampilkan
 * "Kedaluwarsa".
 */
export async function countPendingCustomerTopUps(now: Date = new Date()): Promise<number> {
  const [row] = await db
    .select({ total: sql<number>`COUNT(*)::int` })
    .from(customerTopupIntents)
    .where(
      and(
        eq(customerTopupIntents.status, 'pending'),
        or(isNull(customerTopupIntents.expiresAt), gt(customerTopupIntents.expiresAt, now)),
      ),
    );

  return row?.total ?? 0;
}

/** Daftar niat top up penumpang untuk dashboard staf, terbaru dulu. */
export async function listCustomerTopUpIntents(input: {
  status?: CustomerTopupStatus | undefined;
  userId?: string | undefined;
  limit?: number | undefined;
  cursor?: string | null;
}): Promise<{ items: CustomerTopUpAdminDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(input.limit ?? 20);
  const cursor: Cursor | null = input.cursor ? decodeCursor(input.cursor) : null;

  const conditions: SQL[] = [];
  const cursorWhere = cursorCondition(
    customerTopupIntents.createdAt,
    customerTopupIntents.id,
    cursor,
  );
  if (cursorWhere) conditions.push(cursorWhere);
  if (input.status) conditions.push(eq(customerTopupIntents.status, input.status));
  if (input.userId) conditions.push(eq(customerTopupIntents.userId, input.userId));

  const rows = await db
    .select({
      intent: customerTopupIntents,
      customerName: users.name,
      customerPhone: users.phone,
      // Left join: penumpang yang belum punya baris dompet tetap harus muncul di daftar — yang
      // tidak ada adalah saldonya, bukan barisnya.
      customerBalance: wallets.balance,
    })
    .from(customerTopupIntents)
    .innerJoin(users, eq(users.id, customerTopupIntents.userId))
    .leftJoin(wallets, eq(wallets.userId, customerTopupIntents.userId))
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(desc(customerTopupIntents.createdAt), desc(customerTopupIntents.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.intent.id, createdAt: row.intent.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) =>
      toCustomerTopUpAdminDTO(entry.row.intent, {
        name: entry.row.customerName,
        phone: entry.row.customerPhone,
        balance: entry.row.customerBalance ?? 0,
      }),
    ),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

async function loadCustomerTopUpAdmin(id: string): Promise<CustomerTopUpAdminDTO> {
  const [row] = await db
    .select({
      intent: customerTopupIntents,
      customerName: users.name,
      customerPhone: users.phone,
      customerBalance: wallets.balance,
    })
    .from(customerTopupIntents)
    .innerJoin(users, eq(users.id, customerTopupIntents.userId))
    .leftJoin(wallets, eq(wallets.userId, customerTopupIntents.userId))
    .where(eq(customerTopupIntents.id, id))
    .limit(1);

  if (!row) throw notFound('Top up tidak ditemukan.');
  return toCustomerTopUpAdminDTO(row.intent, {
    name: row.customerName,
    phone: row.customerPhone,
    balance: row.customerBalance ?? 0,
  });
}

export interface CustomerTopUpSyncResult extends CustomerTopUpSettlement {
  intent: CustomerTopUpAdminDTO;
}

/**
 * Menyinkronkan satu niat top up penumpang dengan gateway.
 *
 * Saldo tidak disentuh di sini: statusnya diambil dari gateway lalu diserahkan ke
 * `settleCustomerTopUpFromNotification` — jalur yang sama dengan notifikasi sungguhan,
 * termasuk verifikasi tanda tangan dan klaim `pending → paid`. Tanpa ini, staf yang menekan
 * **Sinkronkan** untuk penumpang akan melewati klaim idempoten yang justru melindungi saldo.
 */
export async function syncCustomerTopUp(input: { id: string }): Promise<CustomerTopUpSyncResult> {
  const [intent] = await db
    .select()
    .from(customerTopupIntents)
    .where(eq(customerTopupIntents.id, input.id))
    .limit(1);

  if (!intent) throw notFound('Top up tidak ditemukan.');

  // Hanya baris `pending` yang punya sesuatu untuk disinkronkan; status lain sudah final.
  if (intent.status !== 'pending') {
    throw businessError(
      'TOPUP_NOT_PENDING',
      'Top up ini sudah selesai, jadi tidak ada yang perlu disinkronkan lagi.',
    );
  }

  const status = await fetchTransactionStatus(intent.id);

  const settlement = await settleCustomerTopUpFromNotification({
    orderId: status.orderId,
    statusCode: status.statusCode,
    grossAmount: status.grossAmount,
    signatureKey: status.signatureKey,
    transactionStatus: status.transactionStatus,
    fraudStatus: status.fraudStatus,
  });

  return { ...settlement, intent: await loadCustomerTopUpAdmin(intent.id) };
}

async function claimIntent(id: string, status: 'expired' | 'failed'): Promise<boolean> {
  const claimed = await db
    .update(customerTopupIntents)
    .set({ status, updatedAt: new Date() })
    .where(and(eq(customerTopupIntents.id, id), eq(customerTopupIntents.status, 'pending')))
    .returning({ id: customerTopupIntents.id });

  return claimed.length > 0;
}
