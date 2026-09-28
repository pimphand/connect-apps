import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { cancelOrderSchema } from '@/schemas/orders';
import { cancelOrderByStaff } from '@/server/order.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'order:cancel');

  const body = await readJsonBody(request);
  const input = parseWithSchema(cancelOrderSchema, body);

  const order = await cancelOrderByStaff({
    staff,
    orderId: params.id ?? '',
    reason: input.reason,
    ip: getClientIp(request),
  });

  return ok(order);
};
