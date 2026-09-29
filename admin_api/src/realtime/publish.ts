import { logger } from '@/lib/logging';
import type { ChannelEvent, OrderChannelEvent } from '@/types/realtime';

/** Stub Durable Object yang dipakai dari worker (RPC). */
export interface OrderChannelStub {
  fetch(request: Request): Promise<Response>;
  broadcast(event: ChannelEvent): Promise<number>;
  stats(): Promise<{ sockets: number; roles: string[] }>;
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
 * Menyiarkan event ke semua klien WebSocket order tersebut.
 *
 * Selalu best-effort: request inti (simpan lokasi, ubah status order) tidak boleh
 * gagal hanya karena kanal realtime bermasalah — kegagalan cukup dicatat di log.
 * Karena itu fungsi ini tidak melempar.
 */
export async function publishOrderEvent(event: OrderChannelEvent): Promise<void> {
  const namespace = await channelNamespace();
  if (!namespace) return;

  try {
    await namespace.get(namespace.idFromName(event.order_id)).broadcast(event);
  } catch (error) {
    logger.warn('realtime_publish_failed', {
      order_id: event.order_id,
      type: event.type,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/** Jumlah socket aktif untuk satu order — dipakai skrip pengecekan/ops. */
export async function orderChannelStats(orderId: string): Promise<{ sockets: number; roles: string[] } | null> {
  const namespace = await channelNamespace();
  if (!namespace) return null;

  try {
    return await namespace.get(namespace.idFromName(orderId)).stats();
  } catch {
    return null;
  }
}
