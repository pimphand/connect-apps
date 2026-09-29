import { runWithDatabase, type DatabaseRuntimeEnv } from '@/db/client';
import { allowedCorsOrigin, isSameHostOrigin } from '@/lib/http/cors';
import { orderChannelAccess } from '@/server/order.service';

import { matchChannelPath, resolveChannelRequest } from './channels';
import type { OrderChannelNamespace } from './publish';

export type ChannelRuntimeEnv = DatabaseRuntimeEnv & {
  ORDER_CHANNEL?: OrderChannelNamespace | undefined;
};

/**
 * Kanal WebSocket ditangani **worker entry** (`src/worker.ts`), bukan rute Astro.
 * Alasannya: respons upgrade (`status 101` + `webSocket`) harus diteruskan apa adanya —
 * kalau lewat pipeline Astro/middleware, responsnya bisa dibungkus ulang dan upgrade-nya
 * hilang.
 *
 * Tiga jalur kanal yang ada (semuanya lewat sini):
 * - `/api/v1/orders/{id}/channel` — penumpang, driver, staf.
 * - `/api/v1/admin/simulation/requests/channel` — feed permintaan untuk staf.
 * - `/api/v1/driver/orders/channel` — feed tawaran untuk satu driver.
 *
 * Path dan peran yang sah ada di `./channels`; file ini menambahkan dua hal yang hanya
 * bisa diperiksa di sini: origin browser dan kepemilikan order (dari database).
 */
export function isChannelRequest(request: Request): boolean {
  return request.method === 'GET' && matchChannelPath(new URL(request.url).pathname) !== null;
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
  //
  // Halaman di host worker ini sendiri selalu diizinkan: dashboard memang menyimak kanal
  // dari domain yang sama, sedangkan `CORS_ALLOWED_ORIGINS` hanya untuk aplikasi web yang
  // di-deploy terpisah. Tanpa pengecualian itu, halaman kita ditolak 403 dan Firefox
  // melaporkannya sebagai `NS_ERROR_WEBSOCKET_CONNECTION_REFUSED`.
  const origin = request.headers.get('origin');
  if (
    origin !== null &&
    allowedCorsOrigin(origin) === null &&
    !isSameHostOrigin(request.url, origin)
  ) {
    return problem(403, 'ORIGIN_NOT_ALLOWED', 'Origin ini tidak diizinkan membuka kanal realtime.');
  }

  const resolved = await resolveChannelRequest(request);
  if (!resolved.ok) return problem(resolved.status, resolved.code, resolved.message);

  // Kepemilikan order diperiksa ulang dari database, bukan hanya dari tiket:
  // tiket hanya membuktikan identitas pemanggil, bukan (masih) haknya atas order.
  // Kanal feed tidak perlu pemeriksaan ini: kuncinya diturunkan dari identitas di dalam
  // tiket, dan tiket hanya diterbitkan setelah izin staf/driver aktif diperiksa.
  if (resolved.kind === 'order') {
    const allowed = await runWithDatabase(runtimeEnv, () =>
      orderChannelAccess(resolved.key, {
        role: resolved.claims.role,
        subjectId: resolved.claims.subjectId,
      }),
    );

    if (!allowed) {
      return problem(404, 'NOT_FOUND', 'Order tidak ditemukan.');
    }
  }

  const namespace = runtimeEnv.ORDER_CHANNEL;
  if (!namespace) {
    return problem(501, 'CHANNEL_UNAVAILABLE', 'Kanal realtime belum aktif di worker ini.');
  }

  // Request asli diteruskan apa adanya (URL sudah membawa tiket); DO memverifikasi
  // tiket sekali lagi sebagai pertahanan berlapis.
  return namespace.get(namespace.idFromName(resolved.key)).fetch(request);
}

function problem(status: number, code: string, message: string): Response {
  return new Response(JSON.stringify({ error: { code, message, details: {} } }), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}
