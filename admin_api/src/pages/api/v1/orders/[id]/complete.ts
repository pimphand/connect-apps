import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { driverCanActOnOrder, getOrderDetail, transitionOrder } from '@/server/order.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const orderId = params.id ?? '';
  await driverCanActOnOrder(orderId, driver.driverId);
  // Transisi ke completed juga menyelesaikan pembayaran (ConnectPay didebit di sini).
  await transitionOrder(orderId, 'completed', { type: 'driver', id: driver.driverId }, {
    note: 'Perjalanan selesai',
  });

  return ok(await getOrderDetail(orderId));
};
