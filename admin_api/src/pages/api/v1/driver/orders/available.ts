import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { okList } from '@/lib/http/envelope';
import { conflict } from '@/lib/http/errors';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { resolveOfferPosition } from '@/lib/offer-radius';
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

  // Aplikasi driver tidak mengirim koordinat; pakai posisi tersimpan supaya daftar tidak
  // selalu kosong (lihat `resolveOfferPosition`).
  const position = resolveOfferPosition(
    { lat: input.lat, lng: input.lng },
    { lat: profile.lastLat, lng: profile.lastLng },
  );

  const page = await listAvailableOrdersForDriver({
    // Order yang pernah ditolak driver ini tidak muncul lagi di daftar; tawaran yang belum
    // dijawab tetap tampil sampai ordernya diambil orang (lihat `listAvailableOrdersForDriver`).
    driverId: driver.driverId,
    lat: position.lat,
    lng: position.lng,
    radiusMeters,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: null });
};
