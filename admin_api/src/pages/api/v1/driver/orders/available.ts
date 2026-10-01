import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { okList } from '@/lib/http/envelope';
import { conflict } from '@/lib/http/errors';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { driverAvailableOrdersQuerySchema } from '@/schemas/drivers';
import { getDriverById } from '@/server/driver.service';
import { listAvailableOrdersForDriver } from '@/server/order.service';
import { getOfferRadiusMeters } from '@/server/settings.service';

export const prerender = false;

/**
 * **Snapshot** order masuk di sekitar driver. Dipanggil saat aplikasi driver dibuka dan
 * setiap kanal feed tersambung (termasuk setelah putus) — bukan berkala.
 *
 * Setelah itu feed tawaran (`POST /driver/orders/channel-ticket`) yang mendorong
 * `order.available`/`order.removed`, jadi aplikasi tidak perlu meminta daftar berulang kali.
 *
 * Isinya sama dengan kartu tawaran di kanal: hanya `pending`/`searching_driver` tanpa driver,
 * service_type motor (`ojek`/`motor` — versi ini belum melayani mobil), diurutkan jarak ke
 * titik jemput dan dibatasi radius. Nomor telepon customer sengaja tidak dikirim sebelum
 * order diterima (lihat DriverOfferDTO).
 */
export const GET: APIRoute = async ({ request, url }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const input = parseWithSchema(driverAvailableOrdersQuerySchema, readSearchParams(url));

  const profile = await getDriverById(driver.driverId);
  if (profile.status !== 'active') {
    throw conflict('DRIVER_NOT_ACTIVE', 'Akun driver belum aktif sehingga belum bisa menerima order.');
  }

  // Klien tidak perlu (dan tidak boleh) memegang angka radius: kalau tidak dikirim, server
  // memakai pengaturan dashboard yang sedang berlaku.
  const radiusMeters = input.radius_meters ?? (await getOfferRadiusMeters());

  const page = await listAvailableOrdersForDriver({
    lat: input.lat,
    lng: input.lng,
    radiusMeters,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: null });
};
