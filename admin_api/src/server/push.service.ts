import { importPKCS8, SignJWT } from 'jose';

import { env } from '@/env';
import { formatRupiah } from '@/lib/money';
import { logger } from '@/lib/logging';

import {
  listCustomerDeviceTokens,
  listDriverDeviceTokens,
  removeCustomerDevice,
  removeDriverDevice,
} from './device.service';

/**
 * Notifikasi push untuk driver (butir #3 fase 2).
 *
 * Kenapa ada: driver hanya tahu ada order baru kalau aplikasinya sedang terbuka dan kanal
 * realtime-nya tersambung. Begitu aplikasi di latar belakang, order lewat tanpa tanda. Modul
 * ini menutup celah itu **tanpa menambah jalur kedua**: pengirimannya menempel di tempat yang
 * sudah menentukan siapa yang dapat tawaran (`request-feed.service.ts`), jadi radius dan
 * syarat "order masih tersedia" ikut apa adanya.
 *
 * **Gagal-diam, bukan gagal-berisik.** Tanpa kredensial FCM (`FCM_SERVICE_ACCOUNT`), fungsi di
 * sini tidak mengirim apa pun dan hanya mencatat di level debug — driver tetap menerima
 * tawaran lewat kanal realtime seperti sebelumnya. Fitur inti tidak boleh mati karena
 * kredensial eksternal belum diisi; mengisi secretnya saja sudah cukup untuk menyalakannya.
 */

/**
 * Nama kanal notifikasi Android — harus sama dengan yang dibuat `driver_app`.
 *
 * Dua kanal, bukan satu: Android mengelompokkan notifikasi per kanal, dan driver berhak
 * mematikan yang satu tanpa kehilangan yang lain. Menaruh "saldo bertambah" di kanal
 * "Tawaran order" berarti menolak tawaran juga berarti tidak diberi tahu soal uangnya.
 */
export const DRIVER_OFFER_CHANNEL_ID = 'connect_orders';
export const DRIVER_WALLET_CHANNEL_ID = 'connect_wallet';

/**
 * Kanal dompet penumpang — nama yang sama dengan driver, tetapi aplikasi yang berbeda.
 *
 * Nama kanal harus cocok dengan yang dibuat `customer_app`; Android tidak menampilkan
 * notifikasi yang menunjuk kanal yang tidak dikenal (jatuh ke kanal bawaan).
 */
export const CUSTOMER_WALLET_CHANNEL_ID = 'connect_wallet';

interface ServiceAccount {
  client_email?: string;
  private_key?: string;
  project_id?: string;
}

export interface PushConfig {
  projectId: string;
  clientEmail: string;
  privateKey: string;
}

/**
 * Membaca konfigurasi FCM dari environment. `null` = push dimatikan (bukan error).
 *
 * Service account dikirim sebagai **satu nilai JSON** (rahasia worker), bukan beberapa
 * variabel terpisah: menyalin `private_key` yang berisi baris baru ke variabel terpisah adalah
 * sumber kesalahan yang klasik, sedangkan JSON punya satu batas yang jelas.
 */
export function getPushConfig(): PushConfig | null {
  const raw = env.FCM_SERVICE_ACCOUNT?.trim();
  if (!raw) return null;

  try {
    const account = JSON.parse(raw) as ServiceAccount;
    const projectId = env.FCM_PROJECT_ID?.trim() || account.project_id?.trim() || '';
    const clientEmail = account.client_email?.trim() ?? '';
    const privateKey = account.private_key ?? '';

    if (!projectId || !clientEmail || !privateKey) return null;

    return { projectId, clientEmail, privateKey };
  } catch {
    logger.warn('push_config_invalid', { reason: 'FCM_SERVICE_ACCOUNT bukan JSON yang valid' });
    return null;
  }
}

export interface OfferPushInput {
  /** Driver yang benar-benar menerima tawaran (sudah disaring radius di pemanggil). */
  driverIds: readonly string[];
  orderId: string;
  code: string;
  pickupAddress: string;
  total: number;
}

export interface DriverPushResult {
  /** false = kredensial belum diisi; tidak ada yang dikirim dan tidak ada yang gagal. */
  configured: boolean;
  driverCount: number;
  deviceCount: number;
  delivered: number;
}

/** Percobaan ulang tidak dilakukan di sini: notifikasi tawaran cepat basi, dan kanal tetap jaringannya. */
const FCM_SEND_TIMEOUT_MS = 5_000;

interface AccessTokenCache {
  token: string;
  expiresAtMs: number;
}

/** Cache per-isolate. Access token Google berlaku ±1 jam; menyimpannya menghindari tanda tangan JWT tiap notifikasi. */
let accessTokenCache: AccessTokenCache | null = null;

/** Menukar service account menjadi access token OAuth2 (grant JWT-bearer) untuk FCM HTTP v1. */
async function fcmAccessToken(config: PushConfig): Promise<string> {
  const nowMs = Date.now();
  if (accessTokenCache && accessTokenCache.expiresAtMs - 60_000 > nowMs) {
    return accessTokenCache.token;
  }

  const issuedAt = Math.floor(nowMs / 1_000);
  const key = await importPKCS8(config.privateKey.replace(/\\n/g, '\n'), 'RS256');

  const assertion = await new SignJWT({
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
  })
    .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
    .setIssuer(config.clientEmail)
    .setAudience('https://oauth2.googleapis.com/token')
    .setIssuedAt(issuedAt)
    .setExpirationTime(issuedAt + 3_600)
    .sign(key);

  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }).toString(),
  });

  if (!response.ok) {
    throw new Error(`fcm_oauth_${response.status}`);
  }

  const payload = (await response.json()) as { access_token?: string; expires_in?: number };
  if (!payload.access_token) throw new Error('fcm_oauth_no_token');

  accessTokenCache = {
    token: payload.access_token,
    expiresAtMs: nowMs + (payload.expires_in ?? 3_600) * 1_000,
  };

  return accessTokenCache.token;
}

/**
 * Isi satu notifikasi driver.
 *
 * Dipisah dari pengirimannya supaya semua jenis pemberitahuan lewat jalur yang sama — satu
 * tempat yang tahu cara bicara ke FCM, dan `data.type` yang menentukan aplikasi bereaksi apa
 * (bukan teks notifikasinya).
 */
interface DriverPushMessage {
  title: string;
  body: string;
  /** Dibaca aplikasi saat notifikasi diketuk atau tiba di depan. */
  data: Record<string, string>;
  /** Kanal notifikasi Android; nama kanal dibuat `driver_app`. */
  channelId: string;
}

/** Hasil satu pengiriman. `unregistered` memberi tahu pemanggil untuk membuang barisnya. */
type PushSendOutcome = 'ok' | 'unregistered' | 'failed';

/**
 * Mengirim satu notifikasi ke satu token.
 *
 * Balasan `404` / `UNREGISTERED` / `INVALID_ARGUMENT` berarti token sudah tidak sah (aplikasi
 * dihapus, token dirotasi) dan dilaporkan sebagai `unregistered`; **pembuangan barisnya**
 * diserahkan ke pemanggil, karena tabel perangkat driver dan penumpang berbeda. Kegagalan lain
 * dianggap sementara dan tidak menyentuh basis data.
 */
async function sendPushToToken(
  config: PushConfig,
  accessToken: string,
  token: string,
  message: DriverPushMessage,
): Promise<PushSendOutcome> {
  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${config.projectId}/messages:send`,
    {
      method: 'POST',
      headers: {
        authorization: `Bearer ${accessToken}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: message.title, body: message.body },
          data: message.data,
          android: {
            priority: 'high',
            notification: { channel_id: message.channelId },
          },
          apns: {
            headers: { 'apns-priority': '10' },
            payload: { aps: { sound: 'default' } },
          },
        },
      }),
      signal: AbortSignal.timeout(FCM_SEND_TIMEOUT_MS),
    },
  );

  if (response.ok) return 'ok';

  if (response.status === 404 || response.status === 400) {
    const body = await response.text().catch(() => '');
    if (
      response.status === 404 ||
      body.includes('UNREGISTERED') ||
      body.includes('INVALID_ARGUMENT')
    ) {
      return 'unregistered';
    }
  }

  return 'failed';
}

/**
 * Mengirim satu pesan ke semua perangkat milik daftar driver.
 *
 * Selalu best-effort dan **tidak pernah melempar**: pemanggilnya adalah alur yang lebih penting
 * daripada notifikasinya (menyimpan tawaran, menambah saldo), jadi kegagalan kirim tidak boleh
 * ikut menggagalkannya.
 */
async function dispatchDriverPush(input: {
  driverIds: readonly string[];
  message: DriverPushMessage;
  log: Record<string, unknown>;
}): Promise<DriverPushResult> {
  const config = getPushConfig();
  const driverCount = input.driverIds.length;

  if (!config) {
    logger.debug('push_skipped_unconfigured', { ...input.log, driver_count: driverCount });
    return { configured: false, driverCount, deviceCount: 0, delivered: 0 };
  }

  let devices: Awaited<ReturnType<typeof listDriverDeviceTokens>>;
  try {
    devices = await listDriverDeviceTokens(input.driverIds);
  } catch (error) {
    logger.warn('push_devices_failed', {
      ...input.log,
      error: error instanceof Error ? error.message : String(error),
    });
    return { configured: true, driverCount, deviceCount: 0, delivered: 0 };
  }

  if (devices.length === 0) {
    return { configured: true, driverCount, deviceCount: 0, delivered: 0 };
  }

  try {
    const accessToken = await fcmAccessToken(config);
    const results = await Promise.all(
      devices.map((device) =>
        sendPushToToken(config, accessToken, device.token, input.message)
          .then(async (outcome) => {
            // Token yang ditolak FCM dibuang supaya tidak dicoba lagi selamanya.
            if (outcome === 'unregistered') {
              await removeDriverDevice({
                driverId: device.driverId,
                token: device.token,
              }).catch(() => undefined);
            }
            return outcome === 'ok';
          })
          .catch((error) => {
            logger.warn('push_send_failed', {
              ...input.log,
              error: error instanceof Error ? error.message : String(error),
            });
            return false;
          }),
      ),
    );

    return {
      configured: true,
      driverCount,
      deviceCount: devices.length,
      delivered: results.filter(Boolean).length,
    };
  } catch (error) {
    logger.warn('push_dispatch_failed', {
      ...input.log,
      error: error instanceof Error ? error.message : String(error),
    });
    return { configured: true, driverCount, deviceCount: devices.length, delivered: 0 };
  }
}

/**
 * Mengirim notifikasi "order baru" ke perangkat-perangkat driver yang menerima tawaran.
 *
 * Dipanggil **best-effort** dari feed tawaran: kegagalan di sini tidak boleh menggagalkan
 * pembuatan order atau siaran realtime, karena kanal tetap menjadi jalur utama. Jumlah
 * perangkat dibatasi jumlah driver, dan tiap driver hanya menerima pengiriman saat order baru
 * muncul — bukan pengulangan saat ia bergerak.
 */
export async function notifyDriversOfferAvailable(input: OfferPushInput): Promise<DriverPushResult> {
  return dispatchDriverPush({
    driverIds: input.driverIds,
    message: {
      title: 'Order baru di sekitarmu',
      body: `${input.code} · ${input.pickupAddress}`,
      // Order dirujuk di `data` supaya ketukan notifikasi bisa menyorot kartu yang benar.
      data: { type: 'order.available', order_id: input.orderId, code: input.code },
      channelId: DRIVER_OFFER_CHANNEL_ID,
    },
    log: { notification: 'order.available', order_id: input.orderId },
  });
}

/**
 * Mengirim satu notifikasi percobaan ke perangkat seorang driver.
 *
 * Dipakai halaman `/simulasi`: pertanyaan "kenapa notifikasi tidak muncul" tidak bisa dijawab
 * dari aplikasi, karena penyebabnya bisa di empat tempat berbeda — kredensial FCM di server,
 * perangkat yang belum terdaftar, izin notifikasi yang belum diberikan, atau pengiriman yang
 * ditolak. Fungsi ini sengaja mengembalikan `DriverPushResult` **apa adanya** (bukan
 * `true`/`false`): pemanggil bisa membedakan "belum dikonfigurasi" dari "tidak ada perangkat"
 * dari "gagal terkirim".
 *
 * Kanalnya kanal tawaran, karena itulah kanal yang paling penting untuk dicoba.
 */
export async function notifyDriverTestPush(input: { driverId: string }): Promise<DriverPushResult> {
  return dispatchDriverPush({
    driverIds: [input.driverId],
    message: {
      title: 'Tes notifikasi Connect',
      body: 'Notifikasi percobaan dari dashboard. Kalau pesan ini muncul, tawaran order juga akan sampai.',
      data: { type: 'diagnostic.push_test', driver_id: input.driverId },
      channelId: DRIVER_OFFER_CHANNEL_ID,
    },
    log: { notification: 'diagnostic.push_test', driver_id: input.driverId },
  });
}

export interface TopUpPushInput {
  driverId: string;
  /** Nominal yang baru masuk. */
  amount: number;
  /** Saldo dompet setelah penambahan — angka yang ditampilkan aplikasi. */
  balance: number;
}

/**
 * Mengabarkan saldo bertambah ke driver.
 *
 * Kenapa perlu: saldo bisa bertambah tanpa driver menyentuh aplikasinya — notifikasi gateway
 * yang datang terlambat, atau staf menekan **Sinkronkan** di dashboard. Tanpa kabar ini, satu-
 * satunya cara driver tahu adalah membuka ulang layar dompetnya, dan sampai itu terjadi beranda
 * tetap menampilkan saldo lama.
 *
 * `data.type` sengaja `wallet.topup_credited` dengan saldo barunya ikut dikirim: aplikasi
 * memakainya untuk menyegarkan dompet (dan bisa menampilkan angkanya seketika), bukan untuk
 * menebak-nebak dari teks notifikasi.
 */
export async function notifyDriverTopUpCredited(input: TopUpPushInput): Promise<DriverPushResult> {
  return dispatchDriverPush({
    driverIds: [input.driverId],
    message: {
      title: 'Saldo bertambah',
      body: `Top up ${formatRupiah(input.amount)} berhasil. Saldo kamu sekarang ${formatRupiah(input.balance)}.`,
      data: {
        type: 'wallet.topup_credited',
        amount: String(input.amount),
        balance: String(input.balance),
      },
      channelId: DRIVER_WALLET_CHANNEL_ID,
    },
    log: { notification: 'wallet.topup_credited', driver_id: input.driverId },
  });
}

/**
 * Mengirim satu pesan ke semua perangkat milik satu penumpang.
 *
 * Selalu best-effort dan **tidak pernah melempar**: pemanggilnya menambah saldo, alur yang
 * lebih penting daripada notifikasinya. Tidak ada `configured` yang dilaporkan ke UI — penumpang
 * tidak punya halaman diagnostik seperti `/simulasi` milik driver; cukup dicatat di log.
 */
async function dispatchCustomerPush(input: {
  userId: string;
  message: DriverPushMessage;
  log: Record<string, unknown>;
}): Promise<void> {
  const config = getPushConfig();
  if (!config) {
    logger.debug('push_skipped_unconfigured', { ...input.log, customer_id: input.userId });
    return;
  }

  let devices: Awaited<ReturnType<typeof listCustomerDeviceTokens>>;
  try {
    devices = await listCustomerDeviceTokens([input.userId]);
  } catch (error) {
    logger.warn('push_devices_failed', {
      ...input.log,
      error: error instanceof Error ? error.message : String(error),
    });
    return;
  }

  if (devices.length === 0) return;

  try {
    const accessToken = await fcmAccessToken(config);

    await Promise.all(
      devices.map((device) =>
        sendPushToToken(config, accessToken, device.token, input.message)
          .then(async (outcome) => {
            if (outcome === 'unregistered') {
              await removeCustomerDevice({ userId: device.userId, token: device.token }).catch(
                () => undefined,
              );
            }
          })
          .catch((error) => {
            logger.warn('push_send_failed', {
              ...input.log,
              error: error instanceof Error ? error.message : String(error),
            });
          }),
      ),
    );
  } catch (error) {
    logger.warn('push_dispatch_failed', {
      ...input.log,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Mengabarkan saldo bertambah ke penumpang.
 *
 * Kenapa perlu: saldo bisa bertambah tanpa penumpang menyentuh aplikasinya — notifikasi gateway
 * yang datang terlambat, atau staf menekan **Sinkronkan** di dashboard. Tanpa kabar ini, layar
 * isi saldo dan riwayatnya baru benar setelah dibuka ulang, dan beranda tetap menampilkan saldo
 * lama.
 *
 * `data.type` sengaja `wallet.topup_credited` dengan saldo barunya ikut dikirim: aplikasi
 * memakainya untuk menyegarkan dompet dan riwayatnya, bukan menebak dari teks notifikasi.
 */
export async function notifyCustomerTopUpCredited(input: {
  userId: string;
  amount: number;
  balance: number;
}): Promise<void> {
  await dispatchCustomerPush({
    userId: input.userId,
    message: {
      title: 'Saldo bertambah',
      body: `Isi saldo ${formatRupiah(input.amount)} berhasil. Saldo kamu sekarang ${formatRupiah(input.balance)}.`,
      data: {
        type: 'wallet.topup_credited',
        amount: String(input.amount),
        balance: String(input.balance),
      },
      channelId: CUSTOMER_WALLET_CHANNEL_ID,
    },
    log: { notification: 'wallet.topup_credited', user_id: input.userId },
  });
}
