import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { noContent } from '@/lib/http/envelope';
import { logoutSession } from '@/server/auth.service';

export const prerender = false;

/**
 * Cabut refresh token milik driver yang sedang masuk. Token dari pemanggil lain
 * diabaikan (tetap 204) supaya endpoint ini tidak bisa dipakai mencabut sesi orang.
 */
export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const body = (await request.json().catch(() => ({}))) as { refresh_token?: string };
  await logoutSession(body.refresh_token ?? null, driver.driverId);

  return noContent();
};
