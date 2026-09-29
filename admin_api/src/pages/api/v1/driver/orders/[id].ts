import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { driverCanActOnOrder, getOrderDetail } from '@/server/order.service';

export const prerender = false;

/**
 * Detail satu order milik driver — dipakai aplikasi untuk memulihkan layar
 * order aktif setelah dibuka ulang. Order milik driver lain balas 404
 * (sama seperti aksi `arrive`/`start`/`complete`), bukan 403.
 */
export const GET: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const orderId = params.id ?? '';
  await driverCanActOnOrder(orderId, driver.driverId);

  return ok(await getOrderDetail(orderId));
};
