import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema } from '@/lib/http/validate';
import { customerTopupIdParamSchema } from '@/schemas/customer-money';
import { getCustomerTopUp } from '@/server/customer-topup.service';

export const prerender = false;

/**
 * Status satu niat top up milik penumpang pemanggil.
 *
 * Dipanggil saat aplikasi kembali dari halaman pembayaran. Endpoint ini hanya melaporkan
 * status; saldo tetap berubah hanya dari notifikasi gateway. Niat milik pengguna lain balas 404.
 */
export const GET: APIRoute = async ({ request, params }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const { id } = parseWithSchema(customerTopupIdParamSchema, { id: params.id });

  return ok(await getCustomerTopUp({ userId: user.id, id }));
};
