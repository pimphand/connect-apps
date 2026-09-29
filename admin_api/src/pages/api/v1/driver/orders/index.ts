import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { driverOrderListQuerySchema } from '@/schemas/drivers';
import { listOrders } from '@/server/order.service';

export const prerender = false;

/** Order aktif + riwayat milik driver yang sedang masuk (kursor sama seperti list lain). */
export const GET: APIRoute = async ({ request, url }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const input = parseWithSchema(driverOrderListQuerySchema, readSearchParams(url));

  const page = await listOrders({
    scopeDriverId: driver.driverId,
    status: input.status,
    cursor: input.cursor,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
