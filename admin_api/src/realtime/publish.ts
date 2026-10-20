import { env } from '@/env';
import { logger } from '@/lib/logging';
import {
  STAFF_REQUESTS_CHANNEL_KEY,
  driverOffersChannelKey,
  type ChannelEvent,
  type ChannelFeedEvent,
  type OrderChannelEvent,
} from '@/types/realtime';

/**
 * Penyiar event realtime.
 *
 * Koneksi WebSocket kini dipegang **gateway Go** (`ws_gateway/`, container terpisah).
 * Node tidak menyimpan socket apa pun; setiap siaran dikirim lewat HTTP internal
 * (`POST {WS_GATEWAY_URL}/internal/publish`, header `x-internal-token`) dan gateway
 * yang menyebarkannya ke klien kanal tersebut.
 *
 * Semua fungsi di sini **best-effort**: request inti (simpan lokasi, ubah status order)
 * tidak boleh gagal hanya karena kanal realtime bermasalah. Bila `WS_GATEWAY_URL` kosong
 * (mis. `astro dev`), siaran dilewati tanpa error.
 */

/** Batas waktu satu panggilan ke gateway — cukup longgar untuk jaringan compose, tidak menahan request. */
const GATEWAY_TIMEOUT_MS = 3_000;

/** Batas `setTimeout`: nilai lebih besar dari 2^31-1 ms dianggap 1 ms oleh Node. */
const MAX_TIMEOUT_MS = 2_147_483_647;

/** Alarm tawaran per order — pengganti `alarm()` Durable Object. */
const offerDeadlines = new Map<string, NodeJS.Timeout>();

interface Gateway {
  url: string;
  token: string;
}

/** Konfigurasi gateway, atau `null` kalau realtime tidak dikonfigurasi di proses ini. */
function gateway(): Gateway | null {
  const url = env.WS_GATEWAY_URL?.trim();
  const token = env.WS_INTERNAL_TOKEN?.trim();
  if (!url || !token) return null;

  return { url: url.replace(/\/+$/, ''), token };
}

/** Menyiarkan event ke semua klien WebSocket satu kanal. */
export async function publishToChannel(channelKey: string, event: ChannelEvent): Promise<void> {
  const config = gateway();
  if (!config) return;

  try {
    const response = await fetch(`${config.url}/internal/publish`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-internal-token': config.token,
      },
      body: JSON.stringify({ channel_key: channelKey, event }),
      signal: AbortSignal.timeout(GATEWAY_TIMEOUT_MS),
    });

    if (!response.ok) {
      logger.warn('realtime_publish_rejected', {
        channel_key: channelKey,
        type: event.type,
        status: response.status,
      });
    }
  } catch (error) {
    logger.warn('realtime_publish_failed', {
      channel_key: channelKey,
      type: event.type,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Menyiarkan event ke kanal order tersebut (`order.status`, `driver.location`).
 * Kunci kanal order adalah id order itu sendiri.
 */
export async function publishOrderEvent(event: OrderChannelEvent): Promise<void> {
  await publishToChannel(event.order_id, event);
}

/**
 * Menyiarkan perubahan daftar permintaan penumpang ke **feed staf** (halaman `/simulasi`).
 *
 * Satu kanal untuk semua staf: daftar permintaan masuk bukan milik satu orang, jadi
 * membuat kanal per staf hanya menambah koneksi tanpa menambah informasi.
 */
export async function publishStaffRequestsEvent(event: ChannelFeedEvent): Promise<void> {
  await publishToChannel(STAFF_REQUESTS_CHANNEL_KEY, event);
}

/** Menyiarkan tawaran order ke feed milik satu driver. */
export async function publishDriverOffersEvent(
  driverId: string,
  event: ChannelFeedEvent,
): Promise<void> {
  await publishToChannel(driverOffersChannelKey(driverId), event);
}

/**
 * Menjalankan satu langkah tawaran untuk order saat jendela tawarannya habis.
 *
 * Modul penjadwal diimpor **dinamis** supaya tidak ada siklus impor saat modul dimuat:
 * `offer-scheduler.service` mengimpor `publish.ts` (untuk menjadwalkan alarm berikutnya),
 * jadi impor statis di arah sebaliknya akan membuat inisialisasi saling menunggu.
 */
async function advanceOfferFromDeadline(orderId: string): Promise<void> {
  const { advanceOrderOfferFromAlarm } = await import('@/server/offer-scheduler.service');

  const nextAlarmAt = await advanceOrderOfferFromAlarm(orderId);
  if (nextAlarmAt !== null) await scheduleOrderOfferDeadline(orderId, nextAlarmAt);
}

/**
 * Menyetel alarm tawaran sebuah order supaya gelombang berikutnya dijalankan tepat saat
 * jendela sekarang habis (mis. 15 detik).
 *
 * Alarm tetap milik proses Node — gateway hanya mengantar event ke klien. Timer memakai
 * `unref()` supaya tidak menahan proses saat shutdown; kalau proses sempat mati, penjadwal
 * berkala menyelesaikan tawaran yang kedaluwarsa.
 */
export async function scheduleOrderOfferDeadline(orderId: string, atMs: number): Promise<void> {
  const previous = offerDeadlines.get(orderId);
  if (previous) clearTimeout(previous);

  const delay = Math.min(Math.max(atMs - Date.now(), 0), MAX_TIMEOUT_MS);

  const timer = setTimeout(() => {
    offerDeadlines.delete(orderId);

    void advanceOfferFromDeadline(orderId).catch((error: unknown) => {
      logger.warn('offer_alarm_run_failed', {
        order_id: orderId,
        error: error instanceof Error ? error.message : String(error),
      });
    });
  }, delay);

  timer.unref();
  offerDeadlines.set(orderId, timer);
}

/**
 * Membatalkan alarm tawaran sebuah order. Dipanggil begitu order punya driver atau
 * dibatalkan, supaya tidak ada timer yang bangun tanpa guna.
 */
export async function clearOrderOfferDeadline(orderId: string): Promise<void> {
  const timer = offerDeadlines.get(orderId);
  if (!timer) return;

  clearTimeout(timer);
  offerDeadlines.delete(orderId);
}

/** Jumlah socket aktif untuk satu kanal — ditanyakan ke gateway. */
export async function channelStats(
  channelKey: string,
): Promise<{ sockets: number; roles: string[] } | null> {
  const config = gateway();
  if (!config) return null;

  try {
    const response = await fetch(
      `${config.url}/internal/stats?channel_key=${encodeURIComponent(channelKey)}`,
      {
        headers: { 'x-internal-token': config.token },
        signal: AbortSignal.timeout(GATEWAY_TIMEOUT_MS),
      },
    );

    if (!response.ok) return null;

    const data = (await response.json()) as { sockets?: number; roles?: string[] };
    return { sockets: data.sockets ?? 0, roles: data.roles ?? [] };
  } catch {
    return null;
  }
}

/** Jumlah socket aktif untuk satu order. */
export function orderChannelStats(
  orderId: string,
): Promise<{ sockets: number; roles: string[] } | null> {
  return channelStats(orderId);
}
