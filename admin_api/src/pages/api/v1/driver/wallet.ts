import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getDriverWallet } from '@/server/driver-topup.service';

export const prerender = false;

/**
 * Saldo dompet driver + aturan top up yang berlaku (`min_amount`, `max_amount`,
 * `available`).
 *
 * Dibaca sebagai reaksi atas tindakan pengguna — beranda dibuka, atau layar Dompet dibuka —
 * bukan berkala: aturan §5.3 melarang timer yang membaca status berulang kali.
 */
export const GET: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  return ok(await getDriverWallet(driver.driverId));
};
