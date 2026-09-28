import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getCustomerProfile } from '@/server/auth.service';

export const prerender = false;

export const GET: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  return ok(await getCustomerProfile(user.id));
};
