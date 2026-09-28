import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { driverAcceptOrder } from '@/server/order.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const order = await driverAcceptOrder({ driverId: driver.driverId, orderId: params.id ?? '' });

  return ok(order);
};
