import type { APIRoute } from 'astro';

import { requirePrincipal } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { notFound } from '@/lib/http/errors';
import { CHANNEL_TICKET_HEADER, issueChannelTicket } from '@/realtime/channel-ticket';
import { orderChannelAccess } from '@/server/order.service';
import { CHANNEL_HEARTBEAT_SECONDS, CHANNEL_PROTOCOL_VERSION } from '@/types/realtime';

export const prerender = false;

/**
 * Menukar token akses (penumpang/driver) dengan **tiket kanal** berumur 60 detik.
 *
 * WebSocket tidak bisa membawa header `Authorization` di semua klien, sedangkan
 * menaruh token utama di URL berarti token ikut tercatat di log/proxy. Jadi:
 * klien minta tiket → sambung ke kanal dengan tiket → tiket hangus sendiri.
 *
 * Alur klien: sambung → kalau socket ditutup `4401`/gagal, minta tiket baru → ulang
 * dengan backoff. Polling `GET /orders/{id}/track` tetap dipakai sebagai fallback
 * kapan pun socket tidak tersedia.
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

  const { ticket, expiresInSeconds } = await issueChannelTicket({ orderId, ...viewer });
  const socketProtocol = url.protocol === 'https:' ? 'wss:' : 'ws:';

  return ok({
    url: `${socketProtocol}//${url.host}/api/v1/orders/${orderId}/channel`,
    ticket,
    ticket_header: CHANNEL_TICKET_HEADER,
    ticket_query_param: 'ticket',
    expires_in_seconds: expiresInSeconds,
    heartbeat_seconds: CHANNEL_HEARTBEAT_SECONDS,
    protocol_version: CHANNEL_PROTOCOL_VERSION,
  });
};
