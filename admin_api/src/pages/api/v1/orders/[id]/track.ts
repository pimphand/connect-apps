import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getOrderDriverLocation } from '@/server/driver.service';
import { getCustomerOrderDetail } from '@/server/order.service';

export const prerender = false;

/**
 * Fallback polling untuk pelacakan: klien memanggil endpoint ini tiap 5 detik
 * selama order berjalan. Kanal WebSocket belum tersedia di v1.
 */
export const GET: APIRoute = async ({ request, params }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const orderId = params.id ?? '';
  const order = await getCustomerOrderDetail(user.id, orderId);
  const location = await getOrderDriverLocation(orderId);

  return ok({
    order_id: order.id,
    status: order.status,
    driver: order.driver,
    driver_location: location,
    next_poll_seconds: 5,
  });
};
