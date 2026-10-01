import { importPKCS8, SignJWT } from 'jose';

import { env } from '@/env';
import { logger } from '@/lib/logging';

import { listDriverDeviceTokens, removeDriverDevice } from './device.service';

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

/** Nama kanal notifikasi Android — harus sama dengan yang dibuat `driver_app`. */
export const DRIVER_OFFER_CHANNEL_ID = 'connect_orders';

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

export interface OfferPushResult {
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
 * Mengirim satu notifikasi ke satu token.
 *
 * Balasan `404` / `UNREGISTERED` berarti token sudah tidak sah (aplikasi dihapus, token
 * dirotasi). Barisnya dihapus supaya tidak dicoba lagi selamanya; kegagalan lain dianggap
 * sementara dan tidak menyentuh basis data.
 */
async function sendOfferPush(
  config: PushConfig,
  accessToken: string,
  device: { driverId: string; token: string },
  input: OfferPushInput,
): Promise<boolean> {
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
          token: device.token,
          notification: {
            title: 'Order baru di sekitarmu',
            body: `${input.code} · ${input.pickupAddress}`,
          },
          data: {
            type: 'order.available',
            order_id: input.orderId,
            code: input.code,
          },
          android: {
            priority: 'high',
            notification: { channel_id: DRIVER_OFFER_CHANNEL_ID },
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

  if (response.ok) return true;

  if (response.status === 404 || response.status === 400) {
    const body = await response.text().catch(() => '');
    if (
      response.status === 404 ||
      body.includes('UNREGISTERED') ||
      body.includes('INVALID_ARGUMENT')
    ) {
      await removeDriverDevice({ driverId: device.driverId, token: device.token }).catch(
        () => undefined,
      );
    }
  }

  return false;
}

/**
 * Mengirim notifikasi "order baru" ke perangkat-perangkat driver yang menerima tawaran.
 *
 * Dipanggil **best-effort** dari feed tawaran: kegagalan di sini tidak boleh menggagalkan
 * pembuatan order atau siaran realtime, karena kanal tetap menjadi jalur utama. Jumlah
 * perangkat dibatasi jumlah driver, dan tiap driver hanya menerima pengiriman saat order baru
 * muncul — bukan pengulangan saat ia bergerak.
 */
export async function notifyDriversOfferAvailable(input: OfferPushInput): Promise<OfferPushResult> {
  const devices = await listDriverDeviceTokens(input.driverIds);
  const config = getPushConfig();

  if (!config) {
    logger.debug('push_skipped_unconfigured', {
      order_id: input.orderId,
      driver_count: input.driverIds.length,
      device_count: devices.length,
    });
    return {
      configured: false,
      driverCount: input.driverIds.length,
      deviceCount: devices.length,
      delivered: 0,
    };
  }

  if (devices.length === 0) {
    return { configured: true, driverCount: input.driverIds.length, deviceCount: 0, delivered: 0 };
  }

  try {
    const accessToken = await fcmAccessToken(config);
    const results = await Promise.all(
      devices.map((device) =>
        sendOfferPush(config, accessToken, device, input).catch((error) => {
          logger.warn('push_send_failed', {
            order_id: input.orderId,
            error: error instanceof Error ? error.message : String(error),
          });
          return false;
        }),
      ),
    );

    return {
      configured: true,
      driverCount: input.driverIds.length,
      deviceCount: devices.length,
      delivered: results.filter(Boolean).length,
    };
  } catch (error) {
    logger.warn('push_dispatch_failed', {
      order_id: input.orderId,
      error: error instanceof Error ? error.message : String(error),
    });
    return {
      configured: true,
      driverCount: input.driverIds.length,
      deviceCount: devices.length,
      delivered: 0,
    };
  }
}
