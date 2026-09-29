import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { noContent } from '@/lib/http/envelope';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { publishOrderEvent } from '@/realtime/publish';
import { driverLocationSchema } from '@/schemas/drivers';
import { updateDriverLocation } from '@/server/driver.service';
import { buildDriverLocationEvent } from '@/server/route.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  // Klien driver mengirim posisi berkala; batas dibuat longgar tapi tetap dibatasi.
  await enforceRateLimit({ bucket: `driver:location:${driver.driverId}`, limit: 240, windowSeconds: 60 });

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverLocationSchema, body);

  const activeOrderIds = await updateDriverLocation({
    driverId: driver.driverId,
    lat: input.lat,
    lng: input.lng,
  });

  // Siaran realtime (best-effort): klien yang tersambung lewat WebSocket menerima
  // posisi + progres baru seketika, tanpa menunggu polling 5 detik. Order yang
  // dijalani driver ditentukan di `updateDriverLocation` supaya satu query saja.
  await publishDriverLocation({ orderIds: activeOrderIds, lat: input.lat, lng: input.lng });

  return noContent();
};

async function publishDriverLocation(input: {
  orderIds: string[];
  lat: number;
  lng: number;
}): Promise<void> {
  if (input.orderIds.length === 0) return;

  const at = new Date().toISOString();

  for (const orderId of input.orderIds) {
    const event = await buildDriverLocationEvent({
      orderId,
      driverPosition: { lat: input.lat, lng: input.lng },
      at,
    });

    if (event) await publishOrderEvent(event);
  }
}
