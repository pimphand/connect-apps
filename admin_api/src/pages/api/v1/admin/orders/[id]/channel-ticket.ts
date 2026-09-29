import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { notFound } from '@/lib/http/errors';
import { mintChannelTicket } from '@/realtime/channels';
import { orderChannelAccess } from '@/server/order.service';

export const prerender = false;

/**
 * Tiket kanal realtime untuk **dashboard** (padanan
 * `POST /api/v1/orders/{id}/channel-ticket` milik penumpang/driver).
 *
 * Bedanya: di sini identitas datang dari sesi cookie staf, bukan bearer token — browser
 * dashboard tidak memegang token. Tiketnya tetap berumur 60 detik dan hanya berlaku untuk
 * satu kanal, jadi URL WebSocket tidak pernah memuat kredensial berumur panjang.
 *
 * Staf hanya bisa **menyimak** (protokol v1 tidak punya perintah tulis); aksi tetap lewat
 * endpoint HTTP yang diperiksa izinnya.
 */
export const POST: APIRoute = async ({ locals, params, url }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'order:read');

  const orderId = params.id ?? '';
  const viewer = { role: 'staff' as const, subjectId: staff.id };

  if (!(await orderChannelAccess(orderId, viewer))) {
    throw notFound('Order tidak ditemukan.');
  }

  const ticket = await mintChannelTicket({
    kind: 'order',
    key: orderId,
    role: viewer.role,
    subjectId: viewer.subjectId,
    requestUrl: url,
  });

  return ok(ticket);
};
