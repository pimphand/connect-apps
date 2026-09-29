import type { APIRoute } from 'astro';

import { requirePrincipal } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { notFound } from '@/lib/http/errors';
import { mintChannelTicket } from '@/realtime/channels';
import { orderChannelAccess } from '@/server/order.service';

export const prerender = false;

/**
 * Menukar token akses (penumpang/driver) dengan **tiket kanal** berumur 60 detik.
 *
 * WebSocket tidak bisa membawa header `Authorization` di semua klien, sedangkan
 * menaruh token utama di URL berarti token ikut tercatat di log/proxy. Jadi:
 * klien minta tiket → sambung ke kanal dengan tiket → tiket hangus sendiri.
 *
 * Alur klien: sambung → kalau socket ditutup `4401`/gagal, minta tiket baru → ulang
 * dengan backoff. Snapshot `GET /orders/{id}/track` dipakai **saat menyambung** (sekali per
 * sambungan), bukan berkala — kanal ini yang membawa semua pembaruan setelahnya.
 */
export const POST: APIRoute = async ({ request, params, url }) => {
  const principal = await requirePrincipal(request);
  if (principal instanceof Response) return principal;

  const orderId = params.id ?? '';
  const viewer =
    principal.kind === 'customer'
      ? { role: 'customer' as const, subjectId: principal.customer.id }
      : { role: 'driver' as const, subjectId: principal.driverId };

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
