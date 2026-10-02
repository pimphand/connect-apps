import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getActiveCustomerTopUp } from '@/server/customer-topup.service';

export const prerender = false;

/**
 * Tagihan isi saldo yang masih berjalan milik penumpang pemanggil.
 *
 * Dipanggil sekali saat layar isi saldo dibuka — bukan berkala. Tanpa ini, penumpang yang
 * meninggalkan halaman pembayaran lalu membukanya lagi akan melihat formulir nominal baru,
 * padahal server menolak tagihan kedua selama tagihan pertama belum selesai. Yang ditampilkan
 * seharusnya tagihan yang sudah ada, lengkap dengan tombol membukanya lagi.
 *
 * `intent: null` berarti tidak ada yang menunggu — formulir nominal boleh tampil.
 */
export const GET: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  return ok({ intent: await getActiveCustomerTopUp(user.id) });
};
