import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok, okList } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody, readSearchParams } from '@/lib/http/validate';
import { chatListQuerySchema, chatSendSchema } from '@/schemas/chat';
import { orderIdParamSchema } from '@/schemas/orders';
import { listSimulationMessages, sendSimulationMessage } from '@/server/simulation.service';

export const prerender = false;

/**
 * Chat penumpang ↔ driver untuk halaman `/simulasi`.
 *
 * Bedanya dengan `GET`/`POST /api/v1/orders/{id}/messages`: identitas datang dari sesi staf
 * (`simulation:run`), bukan bearer token penumpang/driver — sedangkan pesannya tetap ditulis
 * **atas nama driver yang ditugaskan** (lihat `simulation.service.ts`). Jadi layar penumpang
 * menerima pesan dari nama drivernya, bukan dari "staf", tanpa perlu menambah peran baru di
 * percakapan order.
 *
 * Aturan mainnya sama persis dengan endpoint chat asli karena keduanya memakai service yang
 * sama: `GET` adalah snapshot (sekaligus menandai pesan penumpang sudah dibaca dan
 * memancarkan `chat.read`), `POST` menolak order tanpa driver (409
 * `ORDER_DRIVER_NOT_ASSIGNED`) dan percakapan yang sudah ditutup (`CHAT_CLOSED`).
 *
 * Tidak ada long-polling di sini: halaman `/simulasi` menyimak kanal order yang sama
 * (`chat.message`), dan snapshot diambil sekali per sambungan.
 */
export const GET: APIRoute = async ({ locals, params, url }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });
  const query = parseWithSchema(chatListQuerySchema, readSearchParams(url));

  const page = await listSimulationMessages({ orderId: id, ...query });

  return okList(page.items, { next_cursor: page.nextCursor, has_more: page.hasMore });
};

export const POST: APIRoute = async ({ locals, params, request }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });
  const body = parseWithSchema(chatSendSchema, await readJsonBody(request));

  const message = await sendSimulationMessage({
    orderId: id,
    staffId: staff.id,
    body: body.body,
    ip: getClientIp(request),
  });

  return ok(message, 201);
};
