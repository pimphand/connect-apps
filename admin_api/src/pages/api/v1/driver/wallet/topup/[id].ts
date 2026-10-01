import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema } from '@/lib/http/validate';
import { driverTopupIdParamSchema } from '@/schemas/driver-money';
import { getDriverTopUp } from '@/server/driver-topup.service';

export const prerender = false;

/**
 * Status satu niat top up milik driver pemanggil.
 *
 * Dipanggil saat aplikasi kembali dari halaman pembayaran. Endpoint ini hanya melaporkan
 * status; saldo tetap berubah hanya dari notifikasi gateway. Niat milik driver lain balas 404.
 */
export const GET: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const { id } = parseWithSchema(driverTopupIdParamSchema, { id: params.id });

  return ok(await getDriverTopUp({ driverId: driver.driverId, id }));
};
