import { createHash } from 'node:crypto';

import { AppError, type ErrorDetails } from '@/lib/http/errors';
import { env } from '@/env';

/**
 * Berapa lama halaman pembayaran berlaku, dalam menit.
 *
 * Milik gateway, bukan milik dompet mana pun: satu tagihan yang menggantung terlalu lama
 * menyulitkan rekonsiliasi, sementara yang terlalu singkat membuat pembayaran gagal karena
 * pengguna kehabisan waktu. Karena itu nilainya satu untuk top up penumpang maupun driver.
 */
const TOPUP_EXPIRY_MINUTES = 60;

/**
 * Berapa lama link pembayaran sebuah order berlaku, dalam menit.
 *
 * Jauh lebih panjang daripada tagihan top up karena tautannya **disimpan di order** dan dipakai
 * staf berulang kali — dikirim ke penumpang, dibuka lagi, dipakai membayar. 24 jam adalah batas
 * Snap sendiri, jadi menawarkannya lebih lama tidak ada gunanya.
 */
const ORDER_PAYMENT_EXPIRY_MINUTES = 24 * 60;

/**
 * Satu-satunya tempat yang bicara ke penyedia pembayaran.
 *
 * Dipisah dari layanan top up supaya aturan saldo (klaim idempotensi, batas nominal,
 * pemetaan status) bisa diuji tanpa jaringan maupun database — dan supaya mengganti
 * penyedia tidak menyentuh satu pun aturan uang.
 *
 * Penyedia yang dipakai: **Midtrans Snap**. Alasannya bukan preferensi, melainkan
 * kecocokan bentuknya dengan kebutuhan ini:
 *
 * - satu integrasi sudah mencakup QRIS, virtual account, e-wallet, dan kartu — toko
 *   driver tidak perlu memilih metode satu per satu di aplikasi;
 * - pembayaran terjadi di halaman milik Midtrans, jadi aplikasi ini **tidak pernah**
 *   menyentuh data instrumen pembayaran (tidak ada nomor kartu, tidak ada PIN);
 * - notifikasinya membawa `signature_key` = SHA-512(`order_id` + `status_code` +
 *   `gross_amount` + server key), yang bisa diverifikasi di runtime Worker tanpa SDK.
 */

export const MIDTRANS_PROVIDER = 'midtrans';

const SNAP_SANDBOX_BASE_URL = 'https://app.sandbox.midtrans.com';
const SNAP_PRODUCTION_BASE_URL = 'https://app.midtrans.com';
// Snap dan Core API tinggal di host yang berbeda (`app.` vs `api.`), jadi keduanya butuh
// pasangan alamatnya sendiri. Menukar keduanya menghasilkan 401 yang sama seperti kunci salah.
const CORE_SANDBOX_BASE_URL = 'https://api.sandbox.midtrans.com';
const CORE_PRODUCTION_BASE_URL = 'https://api.midtrans.com';

/** Apakah top up bisa diproses sama sekali. `false` = saldo/mutasi tetap jalan, top up mati. */
export function paymentGatewayConfigured(): boolean {
  return Boolean(env.MIDTRANS_SERVER_KEY);
}

function snapBaseUrl(): string {
  return env.MIDTRANS_IS_PRODUCTION ? SNAP_PRODUCTION_BASE_URL : SNAP_SANDBOX_BASE_URL;
}

function coreBaseUrl(): string {
  return env.MIDTRANS_IS_PRODUCTION ? CORE_PRODUCTION_BASE_URL : CORE_SANDBOX_BASE_URL;
}

/**
 * Tanda tangan notifikasi Midtrans.
 *
 * Sengaja fungsi murni: inilah satu-satunya penjaga yang mencegah orang luar mengklaim
 * "saldo saya sudah dibayar". Kalau tidak bisa diuji tanpa server key sungguhan, ia tidak
 * akan pernah benar-benar diperiksa.
 */
export function midtransSignature(input: {
  orderId: string;
  statusCode: string;
  grossAmount: string;
  serverKey: string;
}): string {
  return createHash('sha512')
    .update(`${input.orderId}${input.statusCode}${input.grossAmount}${input.serverKey}`)
    .digest('hex');
}

export function verifyMidtransSignature(input: {
  orderId: string;
  statusCode: string;
  grossAmount: string;
  signatureKey: string;
}): boolean {
  const serverKey = env.MIDTRANS_SERVER_KEY;
  if (!serverKey) return false;

  const expected = midtransSignature({ ...input, serverKey });

  // Perbandingan panjang-dulu + XOR menyeluruh: `===` pada string bisa berhenti di
  // karakter pertama yang berbeda, dan perbedaan waktu itu cukup untuk menebak tanda
  // tangan karakter demi karakter.
  if (expected.length !== input.signatureKey.length) return false;

  let diff = 0;
  for (let index = 0; index < expected.length; index++) {
    diff |= expected.charCodeAt(index) ^ input.signatureKey.charCodeAt(index);
  }

  return diff === 0;
}

/**
 * Dugaan penyebab kunci ditolak, ditebak dari bentuk kuncinya saja.
 *
 * Midtrans menandai kunci sandbox dengan awalan `SB-Mid-`. Ini hanya petunjuk, bukan penentu.
 * Fungsi murni supaya bisa diuji — salah kunci tidak bisa direproduksi lewat jaringan.
 */
export function serverKeyDiagnostic(
  serverKey: string,
  isProduction: boolean,
): string | null {
  // Kunci `-client-` tidak pernah bisa dipakai di sini: Snap memanggil API dengan
  // **server key** sebagai kredensialnya.
  if (serverKey.includes('-client-')) {
    return 'Kunci yang terpasang adalah CLIENT key, sedangkan Snap memerlukan SERVER key.';
  }

  const looksSandbox = serverKey.startsWith('SB-Mid-');

  if (!isProduction && !looksSandbox) {
    return 'MIDTRANS_IS_PRODUCTION=false (sandbox), tetapi kunci yang terpasang bukan kunci sandbox (kuncinya tidak berawalan "SB-Mid-").';
  }

  if (isProduction && looksSandbox) {
    return 'MIDTRANS_IS_PRODUCTION=true (produksi), tetapi kunci yang terpasang adalah kunci sandbox (berawalan "SB-Mid-").';
  }

  return null;
}

/** Pesan dari gateway; bentuknya tidak dijamin, jadi dibaca hati-hati dan boleh kosong. */
export function extractGatewayMessages(body: unknown): string[] {
  if (!body || typeof body !== 'object') return [];

  const messages = (body as { error_messages?: unknown }).error_messages;
  if (Array.isArray(messages)) {
    return messages.filter((item): item is string => typeof item === 'string');
  }

  const statusMessage = (body as { status_message?: unknown }).status_message;
  return typeof statusMessage === 'string' ? [statusMessage] : [];
}

async function readGatewayMessages(response: Response): Promise<string[]> {
  try {
    return extractGatewayMessages(await response.json());
  } catch {
    // Badan balasan bukan JSON (mis. halaman HTML dari proxy) — tidak ada yang bisa dibaca.
    return [];
  }
}

/** 401/403 tidak akan berhasil kalau diulang; 5xx masih layak dicoba lagi. */
export function isGatewayAuthRejection(status: number): boolean {
  return status === 401 || status === 403;
}

/** Balasan gagal dari gateway jadi `AppError`; dipakai pembuatan tagihan dan pemeriksaan status. */
async function toGatewayError(response: Response, serverKey: string): Promise<AppError> {
  // `{ status: 401 }` saja tidak membedakan kunci salah, kunci tertukar antar-lingkungan, dan
  // kunci client — jadi pesan gateway dan dugaannya ikut dibawa.
  const messages = await readGatewayMessages(response);
  const diagnostic = serverKeyDiagnostic(serverKey, env.MIDTRANS_IS_PRODUCTION);
  const rejected = isGatewayAuthRejection(response.status);

  const details: ErrorDetails = { status: response.status, gateway_messages: messages };
  if (diagnostic) details.diagnostic = diagnostic;

  return new AppError(
    rejected ? 'PAYMENT_GATEWAY_AUTH_FAILED' : 'PAYMENT_GATEWAY_ERROR',
    rejected ? 503 : 502,
    rejected
      ? 'Kredensial gateway pembayaran ditolak. Hubungi admin — mencoba lagi tidak akan berhasil sebelum konfigurasinya diperbaiki.'
      : 'Penyedia pembayaran menolak permintaan. Coba lagi sebentar lagi.',
    details,
  );
}

/**
 * Nominal yang ditulis Midtrans di notifikasi berbentuk string desimal (`"20000.00"`).
 *
 * Diparse, bukan dipercaya: nilai ini dibandingkan dengan nominal yang **kita** minta, jadi
 * notifikasi bernominal berbeda tidak pernah menambah saldo lebih besar dari tagihannya.
 */
export function parseGrossAmount(raw: string): number | null {
  // String kosong harus ditolak lebih dulu: `Number('')` adalah `0`, dan nol yang lolos ke
  // sini akan terlihat seperti nominal sah sebesar nol rupiah.
  const trimmed = raw.trim();
  if (!trimmed) return null;

  const value = Number(trimmed);
  if (!Number.isFinite(value)) return null;

  return Math.round(value);
}

/** Apa yang harus dilakukan terhadap satu niat top up berdasarkan status dari gateway. */
export type TopUpNotificationAction =
  | { kind: 'credit' }
  | { kind: 'expire' }
  | { kind: 'fail'; reason: string }
  | { kind: 'ignore'; reason: string };

/**
 * Pemetaan `transaction_status` Midtrans → aksi kita.
 *
 * Yang perlu ditekankan: **`pending` bukan kegagalan**, dan `capture` baru menjadi uang
 * setelah `fraud_status`-nya `accept`. Keduanya harus `ignore` — kalau tidak, halaman
 * pembayaran yang masih terbuka akan menutup niatnya sendiri.
 *
 * `refund`/`chargeback` sengaja tidak membalik saldo di sini: uangnya sudah masuk dompet
 * driver (dan mungkin sudah dipakai membayar biaya layanan), jadi pembalikannya keputusan
 * manual — dicatat sebagai celah, bukan ditebak-tebak di webhook.
 */
export function planTopUpNotification(input: {
  transactionStatus: string;
  fraudStatus?: string | undefined;
}): TopUpNotificationAction {
  // Status dibandingkan tanpa peduli huruf besar/kecil. Midtrans tidak konsisten di sini:
  // dokumentasi status API-nya sendiri memuat contoh `PENDING` bersamaan dengan `pending`
  // (lihat `docs.midtrans.com/reference/get-transaction-status`). Tanpa normalisasi ini, status
  // yang sudah lunas bisa jatuh ke cabang `default` dan saldo tidak bertambah — padahal uangnya
  // sudah masuk.
  const transactionStatus = input.transactionStatus.trim().toLowerCase();
  const fraudStatus = input.fraudStatus?.trim().toLowerCase();

  switch (transactionStatus) {
    case 'settlement':
      return { kind: 'credit' };

    case 'capture':
      return fraudStatus === 'accept'
        ? { kind: 'credit' }
        : { kind: 'ignore', reason: `capture_${fraudStatus ?? 'unknown'}` };

    case 'pending':
    case 'authorize':
      return { kind: 'ignore', reason: transactionStatus };

    case 'expire':
      return { kind: 'expire' };

    case 'deny':
    case 'cancel':
    case 'failure':
      return { kind: 'fail', reason: transactionStatus };

    case 'refund':
    case 'partial_refund':
    case 'chargeback':
    case 'partial_chargeback':
      return { kind: 'ignore', reason: 'refund_manual_review' };

    default:
      return { kind: 'ignore', reason: `unmapped_${transactionStatus}` };
  }
}

export interface SnapCharge {
  /** Id transaksi/halaman di gateway, untuk penelusuran di dashboard penyedia. */
  providerRef: string | null;
  paymentUrl: string;
}

export interface TopUpCharge extends SnapCharge {
  expiresAt: Date;
}

/**
 * Membuat halaman pembayaran Midtrans Snap.
 *
 * Satu-satunya tempat yang benar-benar memanggil Snap; pesan "belum dikonfigurasi" ikut
 * pemanggil karena konteksnya berbeda bagi staf (top up saldo vs link pembayaran order).
 * Sisanya — kunci, timeout, bentuk balasan, penyambungan `order_id` — sama untuk keduanya,
 * dan itulah yang tidak boleh disalin dua kali.
 */
async function createSnapCharge(input: {
  orderId: string;
  amount: number;
  expiresInMinutes: number;
  unavailableMessage: string;
}): Promise<SnapCharge> {
  const serverKey = env.MIDTRANS_SERVER_KEY;
  if (!serverKey) {
    throw new AppError('PAYMENT_GATEWAY_UNAVAILABLE', 503, input.unavailableMessage);
  }

  let response: Response;
  try {
    response = await fetch(`${snapBaseUrl()}/snap/v1/transactions`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Accept: 'application/json',
        // Midtrans memakai basic auth dengan server key sebagai username dan sandi kosong.
        Authorization: `Basic ${btoa(`${serverKey}:`)}`,
      },
      body: JSON.stringify({
        // `order_id` = id baris kita (uuid). Satu-satunya nilai yang menyambungkan
        // notifikasi yang datang kembali ke barisnya.
        transaction_details: { order_id: input.orderId, gross_amount: input.amount },
        expiry: { unit: 'minutes', duration: input.expiresInMinutes },
      }),
    });
  } catch {
    throw new AppError(
      'PAYMENT_GATEWAY_ERROR',
      502,
      'Tidak bisa menghubungi penyedia pembayaran. Coba lagi sebentar lagi.',
    );
  }

  if (!response.ok) throw await toGatewayError(response, serverKey);

  const body = (await response.json()) as { token?: unknown; redirect_url?: unknown };
  const paymentUrl = typeof body.redirect_url === 'string' ? body.redirect_url : '';

  if (!paymentUrl) {
    throw new AppError(
      'PAYMENT_GATEWAY_ERROR',
      502,
      'Penyedia pembayaran tidak mengembalikan halaman pembayaran.',
    );
  }

  return {
    providerRef: typeof body.token === 'string' ? body.token : null,
    paymentUrl,
  };
}

/**
 * Membuat halaman pembayaran untuk satu niat top up.
 *
 * Kegagalan gateway dilempar sebagai `AppError`, bukan dikembalikan sebagai nilai: pemanggil
 * tidak punya tindakan lain selain membatalkan niatnya, dan niat yang gagal harus terlihat
 * gagal — bukan menggantung `pending` tanpa halaman yang bisa dibuka.
 */
export async function createTopUpCharge(input: {
  orderId: string;
  amount: number;
}): Promise<TopUpCharge> {
  const charge = await createSnapCharge({
    ...input,
    expiresInMinutes: TOPUP_EXPIRY_MINUTES,
    unavailableMessage: 'Top up belum bisa diproses karena gateway pembayaran belum dikonfigurasi.',
  });

  return { ...charge, expiresAt: new Date(Date.now() + TOPUP_EXPIRY_MINUTES * 60_000) };
}

/**
 * Membuat halaman pembayaran untuk satu order — tautan yang dikirim staf ke penumpang.
 *
 * `order_id`-nya sengaja id order (uuid), bukan nomor order: itu satu-satunya nilai yang
 * menyambungkan notifikasi gateway kembali ke baris order ini. Kedaluwarsanya lebih panjang
 * dari tagihan top up karena tautannya disimpan dan dipakai berulang (lihat
 * `ORDER_PAYMENT_EXPIRY_MINUTES`).
 */
export async function createOrderPaymentCharge(input: {
  orderId: string;
  amount: number;
}): Promise<SnapCharge> {
  return createSnapCharge({
    ...input,
    expiresInMinutes: ORDER_PAYMENT_EXPIRY_MINUTES,
    unavailableMessage:
      'Link pembayaran belum bisa dibuat karena gateway pembayaran belum dikonfigurasi.',
  });
}

/** Satu status transaksi dari gateway, sudah berbentuk seperti notifikasi. */
export interface GatewayTransactionStatus {
  orderId: string;
  statusCode: string;
  grossAmount: string;
  signatureKey: string;
  transactionStatus: string;
  fraudStatus?: string | undefined;
}

/**
 * Balasan `GET /v2/{order_id}/status` dipetakan ke bentuk notifikasi.
 *
 * Field yang ikut dihitung di `signature_key` wajib string: `"20000.00"` dan `"20000"`
 * menghasilkan tanda tangan berbeda, jadi menormalkannya akan membuat verifikasi gagal.
 * Bentuk yang tidak sesuai menghasilkan `null`.
 */
export function buildGatewayStatus(body: unknown): GatewayTransactionStatus | null {
  if (!body || typeof body !== 'object') return null;

  const raw = body as Record<string, unknown>;
  const text = (key: string): string | null => {
    const value = raw[key];
    return typeof value === 'string' && value.trim() ? value.trim() : null;
  };

  const orderId = text('order_id');
  const statusCode = text('status_code');
  const grossAmount = text('gross_amount');
  const signatureKey = text('signature_key');
  const transactionStatus = text('transaction_status');

  if (!orderId || !statusCode || !grossAmount || !signatureKey || !transactionStatus) return null;

  return {
    orderId,
    statusCode,
    grossAmount,
    signatureKey,
    transactionStatus,
    fraudStatus: text('fraud_status') ?? undefined,
  };
}

/**
 * Menanyakan status satu transaksi ke gateway (Core API, bukan Snap).
 *
 * Jalur pemulihan saat notifikasi tidak sampai. Hasilnya berbentuk sama dengan notifikasi
 * supaya penyelesaiannya menempuh jalur yang sama, termasuk verifikasi tanda tangan.
 */
export async function fetchTransactionStatus(orderId: string): Promise<GatewayTransactionStatus> {
  const serverKey = env.MIDTRANS_SERVER_KEY;
  if (!serverKey) {
    throw new AppError(
      'PAYMENT_GATEWAY_UNAVAILABLE',
      503,
      'Status top up tidak bisa diperiksa karena gateway pembayaran belum dikonfigurasi.',
    );
  }

  let response: Response;
  try {
    response = await fetch(`${coreBaseUrl()}/v2/${encodeURIComponent(orderId)}/status`, {
      method: 'GET',
      headers: {
        Accept: 'application/json',
        Authorization: `Basic ${btoa(`${serverKey}:`)}`,
      },
    });
  } catch {
    throw new AppError(
      'PAYMENT_GATEWAY_ERROR',
      502,
      'Tidak bisa menghubungi penyedia pembayaran. Coba lagi sebentar lagi.',
    );
  }

  if (!response.ok) throw await toGatewayError(response, serverKey);

  const status = buildGatewayStatus(await response.json().catch(() => null));
  if (!status) {
    throw new AppError(
      'PAYMENT_GATEWAY_ERROR',
      502,
      'Balasan status dari penyedia pembayaran tidak bisa dibaca.',
    );
  }

  return status;
}
