import type { APIRoute } from 'astro';

import { requirePrincipal } from '@/lib/auth/jwt';
import { ok, okList } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody, readSearchParams } from '@/lib/http/validate';
import { chatListQuerySchema, chatSendSchema } from '@/schemas/chat';
import { orderIdParamSchema } from '@/schemas/orders';
import { listOrderMessages, sendOrderMessage, type ChatViewer } from '@/server/chat.service';

export const prerender = false;

/**
 * Chat penumpang ↔ driver untuk satu order.
 *
 * Satu jalur untuk kedua aplikasi, sama seperti aksi order lain (`accept`, `arrive`,
 * `complete`): realm token dibaca dari klaim `role`, lalu **perannya** yang menentukan
 * sudut pandangnya — penumpang melihat pesan `sender_role: driver` sebagai pesan lawan,
 * dan sebaliknya. Aplikasi driver tidak punya jalur `/driver/...` terpisah karena
 * percakapan ini memang satu ruangan, bukan dua.
 *
 * Kanal WebSocket-nya adalah kanal order yang sudah ada
 * (`/api/v1/orders/{id}/channel`, tiket lewat `/channel-ticket`) — di sanalah
 * `chat.message` dan `chat.read` datang. Tidak ada long-polling di sini: `GET` dipakai
 * sebagai snapshot (saat layar dibuka, saat kanal tersambung ulang) dan untuk menggulir
 * riwayat, bukan berkala. Kontrak lengkap: docs/chat_api.md.
 */
async function viewerFrom(request: Request): Promise<ChatViewer | Response> {
  const principal = await requirePrincipal(request);
  if (principal instanceof Response) return principal;

  return principal.kind === 'customer'
    ? { role: 'customer', id: principal.customer.id }
    : { role: 'driver', id: principal.driverId };
}

export const GET: APIRoute = async ({ request, params, url }) => {
  const viewer = await viewerFrom(request);
  if (viewer instanceof Response) return viewer;

  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });
  const query = parseWithSchema(chatListQuerySchema, readSearchParams(url));

  const page = await listOrderMessages({ orderId: id, viewer, ...query });

  return okList(page.items, { next_cursor: page.nextCursor, has_more: page.hasMore });
};

export const POST: APIRoute = async ({ request, params }) => {
  const viewer = await viewerFrom(request);
  if (viewer instanceof Response) return viewer;

  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });
  const body = parseWithSchema(chatSendSchema, await readJsonBody(request));

  const message = await sendOrderMessage({ orderId: id, viewer, body: body.body });

  return ok(message, 201);
};
