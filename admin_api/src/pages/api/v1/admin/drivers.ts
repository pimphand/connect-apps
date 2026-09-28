import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { driverListQuerySchema } from '@/schemas/drivers';
import { listDrivers } from '@/server/driver.service';

export const prerender = false;

export const GET: APIRoute = async ({ url, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'driver:read');

  const input = parseWithSchema(driverListQuerySchema, readSearchParams(url));
  const page = await listDrivers({
    status: input.status,
    online: input.online,
    search: input.search,
    cursor: input.cursor,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
