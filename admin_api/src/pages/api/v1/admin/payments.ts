import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { paymentListQuerySchema } from '@/schemas/payments';
import { listPayments } from '@/server/payment.service';

export const prerender = false;

export const GET: APIRoute = async ({ url, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'payment:read');

  const input = parseWithSchema(paymentListQuerySchema, readSearchParams(url));
  const page = await listPayments({
    status: input.status,
    method: input.method,
    cursor: input.cursor,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
