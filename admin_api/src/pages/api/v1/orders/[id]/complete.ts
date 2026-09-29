import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { completeOrderByDriver } from '@/server/order.service';

export const prerender = false;

/**
 * Driver menyelesaikan perjalanan.
 *
 * Penyelesaian uang (debit penumpang ConnectPay, kredit/penagihan driver) dilakukan di
 * `completeOrderByDriver` → `settleOrderPayment`. Khusus order tunai, biaya layanan
 * dicek lebih dulu di sana supaya saldo driver yang kurang ditolak sebelum status
 * berubah.
 */
export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  return ok(await completeOrderByDriver({ driverId: driver.driverId, orderId: params.id ?? '' }));
};
