import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { completePickupAndStartTrip } from '@/server/order.service';

export const prerender = false;

/**
 * Tombol "sudah sampai" aplikasi driver: menandai driver tiba di titik jemput
 * lalu langsung memulai pengantaran (`trip_started`) dalam satu panggilan.
 *
 * Endpoint `arrive` + `start` tetap tersedia untuk UI dua tombol; keduanya
 * memakai state machine yang sama, jadi urutan order_events selalu utuh.
 */
export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  return ok(await completePickupAndStartTrip({ driverId: driver.driverId, orderId: params.id ?? '' }));
};
