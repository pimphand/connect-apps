import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { noContent } from '@/lib/http/envelope';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverLocationSchema } from '@/schemas/drivers';
import { updateDriverLocation } from '@/server/driver.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  // Klien driver mengirim posisi berkala; batas dibuat longgar tapi tetap dibatasi.
  await enforceRateLimit({ bucket: `driver:location:${driver.driverId}`, limit: 240, windowSeconds: 60 });

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverLocationSchema, body);

  await updateDriverLocation({ driverId: driver.driverId, lat: input.lat, lng: input.lng });

  return noContent();
};
