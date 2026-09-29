import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { orderChannelStats } from '@/realtime/publish';

export const prerender = false;

/**
 * Pemantauan kanal realtime untuk satu order (khusus staff — prefix `/api/v1/admin`
 * sudah dijaga middleware dengan sesi dashboard).
 *
 * Dipakai saat pengecekan manual: berapa socket yang sedang tersambung dan dengan
 * peran apa. `sockets: 0` berarti tidak ada klien yang menyimak; `realtime_active:
 * false` berarti binding Durable Object tidak tersedia di worker tersebut.
 */
export const GET: APIRoute = async ({ params }) => {
  const orderId = params.id ?? '';
  const stats = await orderChannelStats(orderId);

  return ok({
    order_id: orderId,
    realtime_active: stats !== null,
    sockets: stats?.sockets ?? 0,
    roles: stats?.roles ?? [],
  });
};
