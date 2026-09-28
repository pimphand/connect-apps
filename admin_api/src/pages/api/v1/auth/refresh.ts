import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { refreshTokenSchema } from '@/schemas/auth';
import { refreshCustomerSession } from '@/server/auth.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(refreshTokenSchema, body);

  const session = await refreshCustomerSession(input.refresh_token);

  return ok(session);
};
