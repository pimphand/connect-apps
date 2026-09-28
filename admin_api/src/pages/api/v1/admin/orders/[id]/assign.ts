import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { assignOrderSchema } from '@/schemas/orders';
import { assignDriverToOrder } from '@/server/order.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'order:assign');

  const body = await readJsonBody(request);
  const input = parseWithSchema(assignOrderSchema, body);

  const order = await assignDriverToOrder({
    staff,
    orderId: params.id ?? '',
    driverId: input.driver_id,
    ip: getClientIp(request),
  });

  return ok(order);
};
