import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getCustomerWallet } from '@/server/customer-topup.service';

export const prerender = false;

/**
 * Saldo dompet penumpang + aturan top up yang berlaku (`min_amount`, `max_amount`,
 * `available`).
 *
 * Dibaca sebagai reaksi atas tindakan pengguna — beranda atau layar isi saldo dibuka — bukan
 * berkala: aturan §5.3 melarang timer yang membaca status berulang kali.
 */
export const GET: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  return ok(await getCustomerWallet(user.id));
};
