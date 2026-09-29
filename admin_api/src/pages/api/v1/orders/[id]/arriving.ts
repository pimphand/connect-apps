import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { driverCanActOnOrder, getOrderDetail, transitionOrder } from '@/server/order.service';

export const prerender = false;

/**
 * Driver memberi tahu bahwa sedang menuju titik jemput.
 * Transisi `driver_assigned → driver_arriving` harus lewat endpoint ini;
 * `arrive` hanya sah setelahnya (lihat TRANSITIONS di src/types/orders.ts).
 */
export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const orderId = params.id ?? '';
  await driverCanActOnOrder(orderId, driver.driverId);
  await transitionOrder(orderId, 'driver_arriving', { type: 'driver', id: driver.driverId }, {
    note: 'Driver menuju titik jemput',
  });

  return ok(await getOrderDetail(orderId));
};
