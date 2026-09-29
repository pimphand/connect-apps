import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { CHANNEL_TICKET_HEADER } from '@/realtime/channel-ticket';
import { orderTrackQuerySchema } from '@/schemas/orders';
import { CHANNEL_HEARTBEAT_SECONDS, CHANNEL_PROTOCOL_VERSION } from '@/types/realtime';
import { getOrderDriverLocation } from '@/server/driver.service';
import { getTrackedOrderForCustomer } from '@/server/order.service';
import { resolveOrderRoute, routeLegForStatus } from '@/server/route.service';

export const prerender = false;

/**
 * Fallback polling untuk pelacakan: klien memanggil endpoint ini tiap 5 detik
 * selama order berjalan. Kanal WebSocket belum tersedia di v1.
 *
 * Respons memuat geometri rute + progres supaya peta penumpang dan driver identik:
 * sebelum penjemputan selesai `leg=pickup` (driver → titik jemput), setelah
 * `trip_started` `leg=trip` (titik jemput → tujuan). `progress.snapped` adalah
 * posisi motor yang sudah ditempelkan ke garis rute — dipakai untuk menggerakkan
 * ikon motor. Setelah panggilan pertama, klien boleh memakai `include_route=false`
 * supaya geometri tidak dikirim ulang tiap 5 detik.
 *
 * Respons juga membawa `channel` (kanal WebSocket realtime, lihat
 * docs/realtime_channel.md): klien yang bisa memegang socket memakai kanal itu
 * untuk pembaruan seketika, dan tetap memakai endpoint ini sebagai fallback.
 */
export const GET: APIRoute = async ({ request, params, url }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const query = parseWithSchema(orderTrackQuerySchema, readSearchParams(url));
  const orderId = params.id ?? '';

  const { order, driver } = await getTrackedOrderForCustomer(user.id, orderId);
  const location = await getOrderDriverLocation(orderId);

  const resolved = await resolveOrderRoute({
    order,
    leg: routeLegForStatus(order.status),
    driverPosition: location ? { lat: location.lat, lng: location.lng } : null,
    includePoints: query.include_route,
  });

  return ok({
    order_id: order.id,
    status: order.status,
    driver,
    driver_location: location,
    route: resolved?.route ?? null,
    progress: resolved?.progress ?? null,
    channel: {
      path: `/api/v1/orders/${order.id}/channel`,
      ticket_path: `/api/v1/orders/${order.id}/channel-ticket`,
      ticket_query_param: 'ticket',
      ticket_header: CHANNEL_TICKET_HEADER,
      protocol_version: CHANNEL_PROTOCOL_VERSION,
      heartbeat_seconds: CHANNEL_HEARTBEAT_SECONDS,
    },
    next_poll_seconds: 5,
  });
};
