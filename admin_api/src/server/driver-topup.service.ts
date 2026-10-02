import { and, desc, eq, gt, isNull, or, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, driverTopupIntents, driverWallets } from '@/db/schema';
import { AppError, businessError, notFound } from '@/lib/http/errors';
import { assertRupiah, formatRupiah } from '@/lib/money';
import { buildPage, clampLimit, decodeCursor, type Cursor } from '@/lib/pagination';
import {
  DRIVER_MIN_BALANCE_TO_ONLINE,
  DRIVER_TOPUP_MAX_AMOUNT,
  DRIVER_TOPUP_MIN_AMOUNT,
  isDriverTopupStatus,
  type DriverLedgerEntryDTO,
  type DriverTopUpAdminDTO,
  type DriverTopUpIntentDTO,
  type DriverTopupStatus,
  type DriverWalletDTO,
} from '@/types/driver-money';

import {
  applyDriverMutation,
  ensureDriverWallet,
  getDriverBalance,
  listDriverLedger,
} from './driver-wallet.service';
import { cursorCondition } from './paging';
import { notifyDriverTopUpCredited } from './push.service';
import {
  createTopUpCharge,
  fetchTransactionStatus,
  MIDTRANS_PROVIDER,
  parseGrossAmount,
  paymentGatewayConfigured,
  planTopUpNotification,
  verifyMidtransSignature,
} from './payment-gateway.service';

type TopUpIntentRow = typeof driverTopupIntents.$inferSelect;

/**
 * Top up saldo driver: saldo, mutasi, niat top up, dan penyelesaiannya dari notifikasi gateway.
 *
 * Aturan uangnya **tidak** di sini — perubahan saldo tetap lewat `applyDriverMutation` di
 * `driver-wallet.service.ts`, jalur yang sama dengan penghasilan perjalanan dan biaya layanan.
 * Modul ini hanya menambahkan satu hal yang tidak dimiliki jalur lain: sebuah niat top up
 * yang harus diklaim sebelum saldo disentuh (lihat `settleDriverTopUpFromNotification`).
 */

function toDriverTopUpIntentDTO(row: TopUpIntentRow, now = new Date()): DriverTopUpIntentDTO {
  const expired = row.status === 'pending' && row.expiresAt !== null && row.expiresAt <= now;

  return {
    id: row.id,
    amount: row.amount,
    // Kedaluwarsa dilihat dari waktu, bukan hanya dari status: kalau driver membuka layarnya
    // lagi setelah halaman pembayaran mati, tidak ada gunanya menawarkan halaman itu lagi.
    // Barisnya sengaja tetap `pending` di database — notifikasi yang datang terlambat tetap
    // harus bisa menambah saldo, karena uangnya benar-benar sudah dibayar.
    status: expired ? 'expired' : isDriverTopupStatus(row.status) ? row.status : 'pending',
    provider: row.provider,
    payment_url: expired ? null : row.paymentUrl,
    expires_at: row.expiresAt?.toISOString() ?? null,
    paid_at: row.paidAt?.toISOString() ?? null,
    created_at: row.createdAt.toISOString(),
  };
}

/** Satu baris niat top up + identitas drivernya, untuk dashboard staf. */
function toDriverTopUpAdminDTO(
  row: TopUpIntentRow,
  driver: { name: string; phone: string; balance: number },
  now = new Date(),
): DriverTopUpAdminDTO {
  return {
    ...toDriverTopUpIntentDTO(row, now),
    driver_id: row.driverId,
    driver_name: driver.name,
    driver_phone: driver.phone,
    provider_ref: row.providerRef,
    // Dompet yang belum pernah dipakai memang belum punya baris — saldonya nol, bukan galat.
    driver_balance: driver.balance,
  };
}

/** Saldo + aturan top up yang berlaku. */
export async function getDriverWallet(driverId: string): Promise<DriverWalletDTO> {
  return {
    driver_id: driverId,
    balance: await getDriverBalance(driverId),
    currency: 'IDR',
    min_online_balance: DRIVER_MIN_BALANCE_TO_ONLINE,
    topup: {
      available: paymentGatewayConfigured(),
      min_amount: DRIVER_TOPUP_MIN_AMOUNT,
      max_amount: DRIVER_TOPUP_MAX_AMOUNT,
    },
  };
}

export async function listDriverWalletLedger(input: {
  driverId: string;
  limit?: number;
  cursor?: string | null;
}): Promise<{ items: DriverLedgerEntryDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const cursor: Cursor | null = input.cursor ? decodeCursor(input.cursor) : null;

  return listDriverLedger({
    driverId: input.driverId,
    limit: clampLimit(input.limit ?? 20),
    cursor,
  });
}

function assertTopUpAmount(amount: number): number {
  const value = assertRupiah(amount);

  if (value < DRIVER_TOPUP_MIN_AMOUNT || value > DRIVER_TOPUP_MAX_AMOUNT) {
    throw businessError(
      'TOPUP_AMOUNT_OUT_OF_RANGE',
      `Nominal top up harus antara ${formatRupiah(DRIVER_TOPUP_MIN_AMOUNT)} dan ${formatRupiah(DRIVER_TOPUP_MAX_AMOUNT)}.`,
      { min_amount: DRIVER_TOPUP_MIN_AMOUNT, max_amount: DRIVER_TOPUP_MAX_AMOUNT },
    );
  }

  return value;
}

/**
 * Niat top up yang masih menunggu pembayaran dan belum kedaluwarsa, atau `null`.
 *
 * Definisi "masih menunggu" di sini sengaja menyertakan jam, bukan hanya status: baris yang
 * sudah lewat `expires_at` tetap `pending` di database (notifikasi terlambat harus tetap bisa
 * masuk, lihat `toDriverTopUpIntentDTO`), tetapi bagi driver tagihan itu sudah mati — jadi ia
 * tidak boleh ikut memblokir tagihan baru.
 *
 * Dipakai di dua tempat: saat aplikasi membuka layar top up (supaya yang tampil adalah tagihan
 * yang sudah ada) dan sebelum membuat tagihan baru. Keduanya memakai definisi ini, sehingga
 * "yang ditampilkan" dan "yang diblokir" tidak pernah berbeda tafsir.
 */
export async function getActiveDriverTopUp(
  driverId: string,
  now: Date = new Date(),
): Promise<DriverTopUpIntentDTO | null> {
  const [row] = await db
    .select()
    .from(driverTopupIntents)
    .where(
      and(
        eq(driverTopupIntents.driverId, driverId),
        eq(driverTopupIntents.status, 'pending'),
        or(isNull(driverTopupIntents.expiresAt), gt(driverTopupIntents.expiresAt, now)),
      ),
    )
    .orderBy(desc(driverTopupIntents.createdAt), desc(driverTopupIntents.id))
    .limit(1);

  return row ? toDriverTopUpIntentDTO(row, now) : null;
}

/**
 * Membuat niat top up dan halaman pembayarannya.
 *
 * Urutannya sengaja "baris dulu, tagihan kemudian": kalau pembuatan tagihan gagal, yang
 * tertinggal adalah satu baris `failed` yang bisa ditelusuri — bukan tagihan di gateway tanpa
 * baris yang mencatatnya. Dompetnya juga dipastikan ada sejak sekarang supaya notifikasi
 * pertama tidak gagal hanya karena driver belum pernah menerima penghasilan.
 *
 * Satu tagihan berjalan per driver: kalau masih ada niat yang menunggu, yang dikembalikan
 * adalah niat itu — bukan tagihan kedua dengan nominal yang berbeda. Dua tagihan berjalan untuk
 * satu maksud membuat driver bisa membayar dua kali, dan tidak ada yang tahu mana yang harus
 * dipakai.
 */
export async function createDriverTopUp(input: {
  driverId: string;
  amount: number;
}): Promise<DriverTopUpIntentDTO> {
  const amount = assertTopUpAmount(input.amount);

  const active = await getActiveDriverTopUp(input.driverId);
  if (active) {
    throw businessError(
      'TOPUP_ALREADY_PENDING',
      `Masih ada top up ${formatRupiah(active.amount)} yang menunggu pembayaran.`,
      { intent: active },
    );
  }

  await ensureDriverWallet(input.driverId);

  const [intent] = await db
    .insert(driverTopupIntents)
    .values({ driverId: input.driverId, amount, provider: MIDTRANS_PROVIDER })
    .returning();

  if (!intent) throw new AppError('INTERNAL_ERROR', 500, 'Niat top up gagal disimpan.');

  try {
    const charge = await createTopUpCharge({ orderId: intent.id, amount });

    const [charged] = await db
      .update(driverTopupIntents)
      .set({
        providerRef: charge.providerRef,
        paymentUrl: charge.paymentUrl,
        expiresAt: charge.expiresAt,
        updatedAt: new Date(),
      })
      .where(eq(driverTopupIntents.id, intent.id))
      .returning();

    return toDriverTopUpIntentDTO(charged ?? intent);
  } catch (error) {
    await db
      .update(driverTopupIntents)
      .set({ status: 'failed', updatedAt: new Date() })
      .where(eq(driverTopupIntents.id, intent.id));

    throw error;
  }
}

/** Satu niat top up milik driver pemanggil — idnya tidak boleh bisa dibaca driver lain. */
export async function getDriverTopUp(input: {
  driverId: string;
  id: string;
}): Promise<DriverTopUpIntentDTO> {
  const [row] = await db
    .select()
    .from(driverTopupIntents)
    .where(
      and(eq(driverTopupIntents.id, input.id), eq(driverTopupIntents.driverId, input.driverId)),
    )
    .limit(1);

  if (!row) throw notFound('Top up tidak ditemukan.');
  return toDriverTopUpIntentDTO(row);
}

/**
 * Riwayat top up milik driver pemanggil, terbaru dulu.
 *
 * Hanya niat top up — bukan seluruh mutasi saldo; mutasi punya endpointnya sendiri
 * (`/api/v1/driver/wallet/ledger`) karena pertanyaannya berbeda: "top up saya yang mana yang
 * sudah masuk" versus "kok saldo saya berubah". Semua baris difilter `driverId`, jadi riwayat
 * driver lain tidak pernah ikut.
 */
export async function listDriverTopUps(input: {
  driverId: string;
  limit?: number | undefined;
  cursor?: string | null;
}): Promise<{ items: DriverTopUpIntentDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(input.limit ?? 20);
  const cursor: Cursor | null = input.cursor ? decodeCursor(input.cursor) : null;

  const conditions: SQL[] = [eq(driverTopupIntents.driverId, input.driverId)];
  const cursorWhere = cursorCondition(driverTopupIntents.createdAt, driverTopupIntents.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);

  const rows = await db
    .select()
    .from(driverTopupIntents)
    .where(and(...conditions))
    .orderBy(desc(driverTopupIntents.createdAt), desc(driverTopupIntents.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.id, createdAt: row.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toDriverTopUpIntentDTO(entry.row)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

export interface DriverTopUpSettlement {
  outcome: 'credited' | 'already_settled' | 'expired' | 'failed' | 'ignored';
  reason?: string;
  balance?: number;
}

/**
 * Menyelesaikan satu notifikasi pembayaran.
 *
 * Idempotensinya dari **klaim baris niat**, bukan dari ledger: `applyDriverMutation` hanya
 * idempoten per `(order_id, reason)`, dan top up tidak punya order. Karena itu urutannya:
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
export async function settleDriverTopUpFromNotification(input: {
  orderId: string;
  statusCode: string;
  grossAmount: string;
  signatureKey: string;
  transactionStatus: string;
  fraudStatus?: string | undefined;
}): Promise<DriverTopUpSettlement> {
  if (!verifyMidtransSignature(input)) {
    throw new AppError(
      'INVALID_SIGNATURE',
      401,
      'Tanda tangan notifikasi pembayaran tidak valid.',
    );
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
    .from(driverTopupIntents)
    .where(eq(driverTopupIntents.id, input.orderId))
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
    .update(driverTopupIntents)
    .set({ status: 'paid', paidAt: now, updatedAt: now })
    .where(
      and(eq(driverTopupIntents.id, intent.id), eq(driverTopupIntents.status, 'pending')),
    )
    .returning({ id: driverTopupIntents.id });

  if (!claimed) return { outcome: 'already_settled' };

  let creditedBalance: number;

  try {
    const result = await applyDriverMutation({
      driverId: intent.driverId,
      delta: intent.amount,
      reason: 'topup',
    });

    // `applied: false` berarti baris ledger untuk niat ini sudah ada — saldo **tidak** bergerak.
    // Melaporkannya sebagai `credited` akan membuat staf melihat pesan sukses untuk uang yang
    // tidak masuk, jadi hasilnya dibedakan.
    if (!result.applied) {
      return { outcome: 'already_settled', reason: 'ledger_already_applied', balance: result.balance };
    }

    creditedBalance = result.balance;
  } catch (error) {
    await db
      .update(driverTopupIntents)
      .set({ status: 'pending', paidAt: null, updatedAt: new Date() })
      .where(
        and(eq(driverTopupIntents.id, intent.id), eq(driverTopupIntents.status, 'paid')),
      );

    throw error;
  }

  // Dikirim **di luar** blok di atas dengan sengaja: kegagalan notifikasi tidak boleh membuat
  // percabangan "kembalikan niat ke pending" ikut berjalan padahal saldonya sudah bertambah.
  await notifyDriverTopUpCredited({
    driverId: intent.driverId,
    amount: intent.amount,
    balance: creditedBalance,
  });

  return { outcome: 'credited', balance: creditedBalance };
}

/**
 * Jumlah niat top up yang masih menunggu pembayaran. Dipakai penanda sidebar supaya staf
 * melihat antrean yang butuh tindakan tanpa membuka halaman.
 *
 * Baris yang sudah lewat `expires_at` sengaja **tidak** dihitung: di UI statusnya tampil
 * "Kedaluwarsa", jadi menghitungnya di sidebar membuat angkanya tidak cocok dengan daftar.
 * Batasnya sama dengan `toDriverTopUpIntentDTO` (kedaluwarsa saat `expires_at <= now`).
 */
export async function countPendingDriverTopUps(now: Date = new Date()): Promise<number> {
  const [row] = await db
    .select({ total: sql<number>`COUNT(*)::int` })
    .from(driverTopupIntents)
    .where(
      and(
        eq(driverTopupIntents.status, 'pending'),
        or(isNull(driverTopupIntents.expiresAt), gt(driverTopupIntents.expiresAt, now)),
      ),
    );

  return row?.total ?? 0;
}

/** Daftar niat top up untuk dashboard staf, terbaru dulu. */
export async function listDriverTopUpIntents(input: {
  status?: DriverTopupStatus | undefined;
  driverId?: string | undefined;
  limit?: number | undefined;
  cursor?: string | null;
}): Promise<{ items: DriverTopUpAdminDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(input.limit ?? 20);
  const cursor: Cursor | null = input.cursor ? decodeCursor(input.cursor) : null;

  const conditions: SQL[] = [];
  const cursorWhere = cursorCondition(driverTopupIntents.createdAt, driverTopupIntents.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);
  if (input.status) conditions.push(eq(driverTopupIntents.status, input.status));
  if (input.driverId) conditions.push(eq(driverTopupIntents.driverId, input.driverId));

  const rows = await db
    .select({
      intent: driverTopupIntents,
      driverName: drivers.name,
      driverPhone: drivers.phone,
      // Left join: driver yang belum punya baris dompet tetap harus muncul di daftar — yang
      // tidak ada adalah saldonya, bukan barisnya.
      driverBalance: driverWallets.balance,
    })
    .from(driverTopupIntents)
    .innerJoin(drivers, eq(drivers.id, driverTopupIntents.driverId))
    .leftJoin(driverWallets, eq(driverWallets.driverId, driverTopupIntents.driverId))
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(desc(driverTopupIntents.createdAt), desc(driverTopupIntents.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.intent.id, createdAt: row.intent.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) =>
      toDriverTopUpAdminDTO(entry.row.intent, {
        name: entry.row.driverName,
        phone: entry.row.driverPhone,
        balance: entry.row.driverBalance ?? 0,
      }),
    ),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

async function loadDriverTopUpAdmin(id: string): Promise<DriverTopUpAdminDTO> {
  const [row] = await db
    .select({
      intent: driverTopupIntents,
      driverName: drivers.name,
      driverPhone: drivers.phone,
      driverBalance: driverWallets.balance,
    })
    .from(driverTopupIntents)
    .innerJoin(drivers, eq(drivers.id, driverTopupIntents.driverId))
    .leftJoin(driverWallets, eq(driverWallets.driverId, driverTopupIntents.driverId))
    .where(eq(driverTopupIntents.id, id))
    .limit(1);

  if (!row) throw notFound('Top up tidak ditemukan.');
  return toDriverTopUpAdminDTO(row.intent, {
    name: row.driverName,
    phone: row.driverPhone,
    balance: row.driverBalance ?? 0,
  });
}

export interface DriverTopUpSyncResult extends DriverTopUpSettlement {
  intent: DriverTopUpAdminDTO;
}

/**
 * Menyinkronkan satu niat top up dengan gateway.
 *
 * Saldo tidak disentuh di sini: statusnya diambil dari gateway lalu diserahkan ke
 * `settleDriverTopUpFromNotification` — jalur yang sama dengan notifikasi sungguhan, termasuk
 * verifikasi tanda tangan dan klaim `pending → paid`.
 */
export async function syncDriverTopUp(input: { id: string }): Promise<DriverTopUpSyncResult> {
  const [intent] = await db
    .select()
    .from(driverTopupIntents)
    .where(eq(driverTopupIntents.id, input.id))
    .limit(1);

  if (!intent) throw notFound('Top up tidak ditemukan.');

  // Hanya baris `pending` yang punya sesuatu untuk disinkronkan; status lain sudah final.
  // Baris yang kedaluwarsa menurut waktu tetap `pending` di database (lihat
  // `toDriverTopUpIntentDTO`), jadi tetap ikut — notifikasi terlambat harus tetap bisa masuk.
  if (intent.status !== 'pending') {
    throw businessError(
      'TOPUP_NOT_PENDING',
      'Top up ini sudah selesai, jadi tidak ada yang perlu disinkronkan lagi.',
    );
  }

  const status = await fetchTransactionStatus(intent.id);

  const settlement = await settleDriverTopUpFromNotification({
    orderId: status.orderId,
    statusCode: status.statusCode,
    grossAmount: status.grossAmount,
    signatureKey: status.signatureKey,
    transactionStatus: status.transactionStatus,
    fraudStatus: status.fraudStatus,
  });

  return { ...settlement, intent: await loadDriverTopUpAdmin(intent.id) };
}

async function claimIntent(id: string, status: 'expired' | 'failed'): Promise<boolean> {
  const claimed = await db
    .update(driverTopupIntents)
    .set({ status, updatedAt: new Date() })
    .where(and(eq(driverTopupIntents.id, id), eq(driverTopupIntents.status, 'pending')))
    .returning({ id: driverTopupIntents.id });

  return claimed.length > 0;
}
