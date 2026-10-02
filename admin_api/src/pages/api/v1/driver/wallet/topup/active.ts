import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getActiveDriverTopUp } from '@/server/driver-topup.service';

export const prerender = false;

/**
 * Tagihan top up yang masih berjalan milik driver pemanggil.
 *
 * Dipanggil sekali saat layar top up dibuka — bukan berkala. Tanpa ini, driver yang
 * meninggalkan halaman pembayaran lalu membukanya lagi akan melihat formulir nominal baru,
 * padahal server menolak tagihan kedua selama tagihan pertama belum selesai. Yang ditampilkan
 * seharusnya tagihan yang sudah ada, lengkap dengan tombol membukanya lagi.
 *
 * `intent: null` berarti tidak ada yang menunggu — formulir nominal boleh tampil.
 */
export const GET: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  return ok({ intent: await getActiveDriverTopUp(driver.driverId) });
};
