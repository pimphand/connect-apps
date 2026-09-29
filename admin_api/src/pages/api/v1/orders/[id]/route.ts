import type { APIRoute } from 'astro';

import { requirePrincipal } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { businessError } from '@/lib/http/errors';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { orderRouteQuerySchema } from '@/schemas/orders';
import { orderForRouteViewer } from '@/server/order.service';
import { resolveOrderRoute, routeLegForStatus } from '@/server/route.service';

export const prerender = false;

/**
 * Rute untuk peta aplikasi driver & penumpang (lihat docs/route_tracking_flow.md).
 *
 * - `leg=pickup` : titik awal driver → titik jemput (rute realtime driver).
 * - `leg=trip`   : titik jemput → tujuan. Driver boleh memanggilnya sebelum ACC
 *                  untuk melihat rute penumpang; setelah `trip_started` ini rute bersama.
 * - tanpa `leg`  : ditentukan dari status order (lihat routeLegForStatus).
 *
 * Respons `{ route, progress }` sama bentuknya dengan yang dipakai `track`, jadi
 * peta driver dan penumpang menggambar dari data yang identik.
 */
export const GET: APIRoute = async ({ request, params, url }) => {
  const principal = await requirePrincipal(request);
  if (principal instanceof Response) return principal;

  const query = parseWithSchema(orderRouteQuerySchema, readSearchParams(url));
  const order = await orderForRouteViewer({ orderId: params.id ?? '', viewer: principal });
  const leg = query.leg ?? routeLegForStatus(order.status);

  const resolved = await resolveOrderRoute({ order, leg, includePoints: query.include_route });

  if (!resolved) {
    throw businessError(
      'ROUTE_UNAVAILABLE',
      leg === 'pickup'
        ? 'Rute penjemputan belum tersedia: posisi driver belum diketahui.'
        : 'Rute order belum tersedia.',
      { leg },
    );
  }

  return ok({ route: resolved.route, progress: resolved.progress });
};
