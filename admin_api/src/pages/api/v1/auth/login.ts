import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { getClientIp, getUserAgent } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { customerLoginSchema } from '@/schemas/auth';
import { loginCustomer } from '@/server/auth.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(customerLoginSchema, body);

  const session = await loginCustomer({
    email: input.email,
    password: input.password,
    ip: getClientIp(request),
    userAgent: getUserAgent(request),
    device: input.device,
  });

  return ok(session);
};
