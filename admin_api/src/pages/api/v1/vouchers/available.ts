import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { availableVouchersQuerySchema } from '@/schemas/vouchers';
import { listAvailableVouchers } from '@/server/voucher.service';

export const prerender = false;

export const GET: APIRoute = async ({ request, url }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const input = parseWithSchema(availableVouchersQuerySchema, readSearchParams(url));
  const vouchers = await listAvailableVouchers({ userId: user.id, fare: input.fare });

  return ok(vouchers);
};
