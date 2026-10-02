import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { getClientIp, getUserAgent } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverLoginSchema } from '@/schemas/auth';
import { loginDriver } from '@/server/auth.service';

export const prerender = false;

/**
 * Login aplikasi driver (telepon + password) — menghasilkan token audience
 * `connect-driver`. Pendaftaran akun dilakukan admin, jadi tidak ada endpoint
 * registrasi di sini.
 */
export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(driverLoginSchema, body);

  const session = await loginDriver({
    phone: input.phone,
    password: input.password,
    ip: getClientIp(request),
    userAgent: getUserAgent(request),
    device: input.device,
  });

  return ok(session);
};
