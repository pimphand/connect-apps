import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { noContent } from '@/lib/http/envelope';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverLocationSchema } from '@/schemas/drivers';
import { recordDriverLocation } from '@/server/driver.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  // Aplikasi driver melaporkan posisinya berkala saat order berjalan — itu aliran data,
  // bukan pembacaan berkala; batas dibuat longgar tapi tetap dibatasi.
  await enforceRateLimit({ bucket: `driver:location:${driver.driverId}`, limit: 240, windowSeconds: 60 });

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverLocationSchema, body);

  // Satu panggilan menyimpan posisi sekaligus menyiarkan `driver.location` ke kanal
  // realtime order yang sedang dijalani (lihat `recordDriverLocation`), jadi klien
  // tersambung menerima posisi baru seketika.
  await recordDriverLocation({
    driverId: driver.driverId,
    lat: input.lat,
    lng: input.lng,
  });

  return noContent();
};
