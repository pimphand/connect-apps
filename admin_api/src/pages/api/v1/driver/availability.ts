import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverAvailabilitySchema } from '@/schemas/drivers';
import { setDriverAvailability } from '@/server/driver.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverAvailabilitySchema, body);

  const updated = await setDriverAvailability({
    driverId: driver.driverId,
    isOnline: input.is_online,
    lat: input.lat,
    lng: input.lng,
  });

  return ok(updated);
};
