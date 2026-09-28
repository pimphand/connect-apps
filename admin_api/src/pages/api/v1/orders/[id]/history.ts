import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getCustomerOrderDetail } from '@/server/order.service';

export const prerender = false;

export const GET: APIRoute = async ({ request, params }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const orderId = params.id ?? '';
  const order = await getCustomerOrderDetail(user.id, orderId);

  return ok({
    order_id: order.id,
    code: order.code,
    status: order.status,
    pickup: order.pickup,
    drop: order.drop,
    fare: order.fare,
    discount: order.discount,
    total: order.total,
    payment_method: order.payment_method,
    timeline: order.timeline,
    created_at: order.created_at,
  });
};
