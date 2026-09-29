import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { getDriverDetail } from '@/server/driver.service';

export const prerender = false;

/**
 * Profil driver untuk aplikasi: data diri, kendaraan, dokumen beserta status
 * verifikasi (layar "menunggu verifikasi" saat `status: "pending"`), dan
 * ringkasan order selesai/batal.
 */
export const GET: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  return ok(await getDriverDetail(driver.driverId));
};
