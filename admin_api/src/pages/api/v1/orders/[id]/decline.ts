import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { driverDeclineOrder } from '@/server/order.service';

export const prerender = false;

/**
 * Driver menolak order dari daftar \"order di sekitar\" atau dari tawaran gelombang.
 *
 * Tidak mengubah status order (penolakan bukan pembatalan). Dampaknya: driver ini tidak
 * ditawari lagi untuk order tersebut, penalti skor menolak bila tawarannya sedang aktif
 * (sekali — idempoten), dan kartunya dihapus dari feed driver ini.
 */
export const POST: APIRoute = async ({ request, params }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  await driverDeclineOrder({ driverId: driver.driverId, orderId: params.id ?? '' });

  return ok({ declined: true });
};
