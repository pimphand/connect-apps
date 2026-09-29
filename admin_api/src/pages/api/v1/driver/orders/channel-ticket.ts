import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { conflict } from '@/lib/http/errors';
import { mintChannelTicket } from '@/realtime/channels';
import { getDriverById } from '@/server/driver.service';
import { driverOffersChannelKey } from '@/types/realtime';

export const prerender = false;

/**
 * Tiket kanal **feed tawaran** untuk aplikasi driver.
 *
 * Padanan `GET /driver/orders/available`, tetapi didorong event: setelah tersambung, aplikasi
 * tidak perlu memanggil daftar order secara berkala — `order.available` datang saat ada order
 * baru di dalam radius, `order.removed` saat order itu diambil orang lain atau dibatalkan.
 *
 * Kunci kanalnya diturunkan dari id driver di token (bukan dari apa pun yang dikirim klien),
 * jadi satu driver tidak mungkin menyimak tawaran driver lain.
 */
export const POST: APIRoute = async ({ request, url }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const profile = await getDriverById(driver.driverId);
  if (profile.status !== 'active') {
    throw conflict('DRIVER_NOT_ACTIVE', 'Akun driver belum aktif sehingga belum bisa menerima order.');
  }

  const ticket = await mintChannelTicket({
    kind: 'driver-offers',
    key: driverOffersChannelKey(driver.driverId),
    role: 'driver',
    subjectId: driver.driverId,
    requestUrl: url,
  });

  return ok(ticket);
};
