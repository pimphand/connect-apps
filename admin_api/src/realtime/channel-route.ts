import { runWithDatabase, type DatabaseRuntimeEnv } from '@/db/client';
import { allowedCorsOrigin } from '@/lib/http/cors';
import { orderChannelAccess } from '@/server/order.service';

import { CHANNEL_TICKET_HEADER, verifyChannelTicket } from './channel-ticket';
import type { OrderChannelNamespace } from './publish';

const CHANNEL_PATH = /^\/api\/v1\/orders\/([^/]+)\/channel$/;

export type ChannelRuntimeEnv = DatabaseRuntimeEnv & {
  ORDER_CHANNEL?: OrderChannelNamespace | undefined;
};

/**
 * Kanal WebSocket order ditangani **worker entry** (`src/worker.ts`), bukan rute
 * Astro. Alasannya: respons upgrade (`status 101` + `webSocket`) harus diteruskan
 * apa adanya — kalau lewat pipeline Astro/middleware, responsnya bisa dibungkus
 * ulang dan upgrade-nya hilang.
 *
 * Path ini satu-satunya jalur realtime; semua perubahan data tetap lewat endpoint
 * HTTP biasa (`/driver/location`, `/orders/{id}/…`).
 */
export function isChannelRequest(request: Request): boolean {
  return request.method === 'GET' && CHANNEL_PATH.test(new URL(request.url).pathname);
}

export async function handleChannelRequest(
  request: Request,
  runtimeEnv: ChannelRuntimeEnv,
): Promise<Response> {
  if (request.headers.get('upgrade')?.toLowerCase() !== 'websocket') {
    return problem(426, 'UPGRADE_REQUIRED', 'Endpoint ini hanya melayani koneksi WebSocket.');
  }

  // Kanal ini tidak lewat middleware Astro (upgrade harus diteruskan mentah), jadi
  // kebijakan origin diperiksa di sini juga — browser tidak menerapkan CORS pada
  // WebSocket, dan tanpa pemeriksaan ini halaman mana pun bisa mencoba menyambung.
  // Klien native tidak mengirim `Origin` dan tetap lolos seperti sebelumnya.
  const origin = request.headers.get('origin');
  if (origin !== null && allowedCorsOrigin(origin) === null) {
    return problem(403, 'ORIGIN_NOT_ALLOWED', 'Origin ini tidak diizinkan membuka kanal realtime.');
  }

  const url = new URL(request.url);
  const orderId = CHANNEL_PATH.exec(url.pathname)?.[1] ?? '';
  const ticket = url.searchParams.get('ticket') ?? request.headers.get(CHANNEL_TICKET_HEADER) ?? '';

  const claims = await verifyChannelTicket(ticket, orderId);
  if (!claims) {
    return problem(401, 'CHANNEL_TICKET_INVALID', 'Tiket kanal tidak valid atau kedaluwarsa.');
  }

  // Kepemilikan order diperiksa ulang dari database, bukan hanya dari tiket:
  // tiket hanya membuktikan identitas pemanggil, bukan (masih) haknya atas order.
  const allowed = await runWithDatabase(runtimeEnv, () =>
    orderChannelAccess(orderId, { role: claims.role, subjectId: claims.subjectId }),
  );

  if (!allowed) {
    return problem(404, 'NOT_FOUND', 'Order tidak ditemukan.');
  }

  const namespace = runtimeEnv.ORDER_CHANNEL;
  if (!namespace) {
    return problem(501, 'CHANNEL_UNAVAILABLE', 'Kanal realtime belum aktif di worker ini.');
  }

  // Request asli diteruskan apa adanya (URL sudah membawa tiket); DO memverifikasi
  // tiket sekali lagi sebagai pertahanan berlapis.
  return namespace.get(namespace.idFromName(orderId)).fetch(request);
}

function problem(status: number, code: string, message: string): Response {
  return new Response(JSON.stringify({ error: { code, message, details: {} } }), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}
