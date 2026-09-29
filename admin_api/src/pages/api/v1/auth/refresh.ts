import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { refreshTokenSchema } from '@/schemas/auth';
import { refreshSession } from '@/server/auth.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(refreshTokenSchema, body);

  // Sadar realm: melayani refresh token penumpang maupun driver.
  const session = await refreshSession(input.refresh_token);

  return ok(session);
};
