import type { APIRoute } from 'astro';

import { noContent } from '@/lib/http/envelope';
import { requireCustomer } from '@/lib/auth/jwt';
import { logoutSession } from '@/server/auth.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const body = (await request.json().catch(() => ({}))) as { refresh_token?: string };
  await logoutSession(body.refresh_token ?? null, user.id);

  return noContent();
};
