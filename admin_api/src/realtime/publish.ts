import {
  STAFF_REQUESTS_CHANNEL_KEY,
  driverOffersChannelKey,
  type ChannelEvent,
  type ChannelFeedEvent,
  type OrderChannelEvent,
} from '@/types/realtime';

import { logger } from '@/lib/logging';

/** Stub Durable Object yang dipakai dari worker (RPC). */
export interface OrderChannelStub {
  fetch(request: Request): Promise<Response>;
  broadcast(event: ChannelEvent): Promise<number>;
  stats(): Promise<{ sockets: number; roles: string[] }>;
  /** Menyetel alarm pengingat gelombang tawaran order ini pada `atMs` (epoch milidetik). */
  scheduleOfferDeadline(atMs: number): Promise<void>;
  /** Membatalkan alarm tawaran (order sudah diambil/dibatalkan). */
  clearOfferDeadline(): Promise<void>;
}

/** Bentuk minimal binding DO — cukup untuk `idFromName` + `get`. */
export interface OrderChannelNamespace {
  idFromName(name: string): DurableObjectId;
  get(id: DurableObjectId): OrderChannelStub;
}

let cached: OrderChannelNamespace | null | undefined;

/**
 * Binding DO diambil **dinamis**: modul ini ikut dirantai oleh kode yang juga
 * dipakai di luar Worker (skrip `db:seed` memanggil `transitionOrder`, dan unit
 * test) — di runtime Node `cloudflare:workers` tidak ada, jadi import statis akan
 * mematahkan skrip. Kalau binding tidak tersedia, event cukup dilewati.
 */
async function channelNamespace(): Promise<OrderChannelNamespace | null> {
  if (cached !== undefined) return cached;

  try {
    const { env } = await import('cloudflare:workers');
    cached = (env as { ORDER_CHANNEL?: OrderChannelNamespace }).ORDER_CHANNEL ?? null;
  } catch {
    cached = null;
  }

  return cached;
}

/**
 * Menyiarkan event ke semua klien WebSocket satu kanal.
 *
 * Selalu best-effort: request inti (simpan lokasi, ubah status order) tidak boleh
 * gagal hanya karena kanal realtime bermasalah — kegagalan cukup dicatat di log.
 * Karena itu fungsi ini tidak melempar.
 */
export async function publishToChannel(channelKey: string, event: ChannelEvent): Promise<void> {
  const namespace = await channelNamespace();
  if (!namespace) return;

  try {
    await namespace.get(namespace.idFromName(channelKey)).broadcast(event);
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
 * Menyetel alarm DO order supaya gelombang tawaran berikutnya dijalankan tepat saat jendela
 * sekarang habis (mis. 15 detik). Cron Cloudflare minimumnya satu menit, jadi tanpa alarm ini
 * pengalihan order ke driver lain baru terjadi hingga satu menit terlambat.
 *
 * Best-effort seperti siaran lain: kegagalan menyetel alarm tidak boleh menggagalkan pembuatan
 * order — cron tetap menjadi jaring pengaman.
 */
export async function scheduleOrderOfferDeadline(orderId: string, atMs: number): Promise<void> {
  const namespace = await channelNamespace();
  if (!namespace) return;

  try {
    await namespace.get(namespace.idFromName(orderId)).scheduleOfferDeadline(atMs);
  } catch (error) {
    logger.warn('offer_alarm_schedule_failed', {
      order_id: orderId,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Membatalkan alarm tawaran sebuah order. Dipanggil begitu order punya driver atau dibatalkan,
 * supaya tidak ada bangun-tidur DO yang tidak perlu (handler alarm juga sudah memeriksa
 * kelayakan order, jadi ini murni penghematan).
 */
export async function clearOrderOfferDeadline(orderId: string): Promise<void> {
  const namespace = await channelNamespace();
  if (!namespace) return;

  try {
    await namespace.get(namespace.idFromName(orderId)).clearOfferDeadline();
  } catch (error) {
    logger.warn('offer_alarm_clear_failed', {
      order_id: orderId,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/** Jumlah socket aktif untuk satu kanal — dipakai skrip pengecekan/ops. */
export async function channelStats(
  channelKey: string,
): Promise<{ sockets: number; roles: string[] } | null> {
  const namespace = await channelNamespace();
  if (!namespace) return null;

  try {
    return await namespace.get(namespace.idFromName(channelKey)).stats();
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
