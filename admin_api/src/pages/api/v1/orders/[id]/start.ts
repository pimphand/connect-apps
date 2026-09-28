import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { driverCanActOnOrder, getOrderDetail, transitionOrder } from '@/server/order.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const orderId = params.id ?? '';
  await driverCanActOnOrder(orderId, driver.driverId);
  await transitionOrder(orderId, 'trip_started', { type: 'driver', id: driver.driverId }, {
    note: 'Perjalanan dimulai',
  });

  return ok(await getOrderDetail(orderId));
};
