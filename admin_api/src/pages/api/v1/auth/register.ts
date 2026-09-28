import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { readJsonBody, parseWithSchema } from '@/lib/http/validate';
import { registerCustomerSchema } from '@/schemas/auth';
import { registerCustomer } from '@/server/auth.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(registerCustomerSchema, body);

  const session = await registerCustomer({
    ...input,
    ip: getClientIp(request),
  });

  return ok(session, 201);
};
