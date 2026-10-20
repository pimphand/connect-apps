import { env } from '@/env';
import { allowedCorsOrigin, isSameHostOrigin } from '@/lib/http/cors';
import { orderChannelAccess } from '@/server/order.service';

import type { ChannelTicketClaims } from './channel-ticket';
import { resolveChannelRequest, type ChannelKind } from './channels';

/**
 * Otorisasi kanal WebSocket — dipanggil dari **API internal** (`src/server/main.ts`,
 * `POST /internal/channel/authorize`) oleh gateway Go sebelum menerima upgrade.
 * Aturan akses sengaja tetap di sini supaya tidak disalin ke dua bahasa, dan tidak lewat
 * pipeline Astro/middleware karena bukan request pengguna langsung.
 *
 * Tiga jalur kanal yang ada (semuanya lewat sini):
 * - `/api/v1/orders/{id}/channel` — penumpang, driver, staf.
 * - `/api/v1/admin/simulation/requests/channel` — feed permintaan untuk staf.
 * - `/api/v1/driver/orders/channel` — feed tawaran untuk satu driver.
 *
 * Path dan peran yang sah ada di `./channels`; file ini menambahkan dua hal yang hanya
 * bisa diperiksa di sini: origin browser dan kepemilikan order (dari database).
 */

export type ChannelAuthorization =
  | { ok: true; kind: ChannelKind; key: string; claims: ChannelTicketClaims }
  | { ok: false; status: number; code: string; message: string };

function reject(status: number, code: string, message: string): ChannelAuthorization {
  return { ok: false, status, code, message };
}

/**
 * Origin tambahan yang boleh membuka kanal (`WS_ALLOWED_ORIGINS`).
 *
 * Dibutuhkan saat gateway WebSocket punya host sendiri: browser mengirim Origin milik
 * halaman (dashboard), bukan host gateway, sehingga `isSameHostOrigin` tidak lagi cocok.
 */
function allowedRealtimeOrigin(origin: string): boolean {
  if (allowedCorsOrigin(origin) !== null) return true;

  const configured = (env.WS_ALLOWED_ORIGINS ?? '')
    .split(',')
    .map((value) => value.trim().toLowerCase())
    .filter((value) => value.length > 0);

  return configured.includes(origin.trim().toLowerCase());
}

export async function authorizeChannel(request: Request): Promise<ChannelAuthorization> {
  if (request.headers.get('upgrade')?.toLowerCase() !== 'websocket') {
    return reject(426, 'UPGRADE_REQUIRED', 'Endpoint ini hanya melayani koneksi WebSocket.');
  }

  // Kanal ini tidak lewat middleware Astro (upgrade diteruskan mentah), jadi kebijakan
  // origin diperiksa di sini juga — browser tidak menerapkan CORS pada WebSocket, dan
  // tanpa pemeriksaan ini halaman mana pun bisa mencoba menyambung.
  // Klien native tidak mengirim `Origin` dan tetap lolos seperti sebelumnya.
  //
  // Halaman di host ini sendiri selalu diizinkan: dashboard memang menyimak kanal dari
  // domain yang sama, sedangkan `CORS_ALLOWED_ORIGINS` hanya untuk aplikasi web yang
  // di-deploy terpisah. Tanpa pengecualian itu, halaman kita sendiri ditolak 403.
  const origin = request.headers.get('origin');
  if (origin !== null && !allowedRealtimeOrigin(origin) && !isSameHostOrigin(request.url, origin)) {
    return reject(403, 'ORIGIN_NOT_ALLOWED', 'Origin ini tidak diizinkan membuka kanal realtime.');
  }

  const resolved = await resolveChannelRequest(request);
  if (!resolved.ok) return reject(resolved.status, resolved.code, resolved.message);

  // Kepemilikan order diperiksa ulang dari database, bukan hanya dari tiket:
  // tiket hanya membuktikan identitas pemanggil, bukan (masih) haknya atas order.
  // Kanal feed tidak perlu pemeriksaan ini: kuncinya diturunkan dari identitas di dalam
  // tiket, dan tiket hanya diterbitkan setelah izin staf/driver aktif diperiksa.
  if (resolved.kind === 'order') {
    const allowed = await orderChannelAccess(resolved.key, {
      role: resolved.claims.role,
      subjectId: resolved.claims.subjectId,
    });

    if (!allowed) {
      return reject(404, 'NOT_FOUND', 'Order tidak ditemukan.');
    }
  }

  return resolved;
}
