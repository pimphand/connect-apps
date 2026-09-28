import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { orderListQuerySchema } from '@/schemas/orders';
import { listOrders } from '@/server/order.service';

export const prerender = false;

export const GET: APIRoute = async ({ url, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'order:read');

  const input = parseWithSchema(orderListQuerySchema, readSearchParams(url));
  const page = await listOrders({
    status: input.status,
    serviceType: input.service,
    paymentMethod: input.payment_method,
    customerId: input.customer_id,
    driverId: input.driver_id,
    from: input.from,
    to: input.to,
    cursor: input.cursor,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
