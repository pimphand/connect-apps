import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { AppError, notFound } from '@/lib/http/errors';
import { readDriverAsset } from '@/server/driver-asset.service';
import { getDriverPhotoAsset } from '@/server/driver.service';

export const prerender = false;

/**
 * Foto profil driver — **hanya baca**.
 *
 * Menyimpan dan menghapusnya sengaja bukan wewenang pemiliknya: foto profil adalah penanda
 * identitas yang dipakai penumpang untuk mencocokkan orang yang datang dengan yang terdaftar,
 * jadi yang boleh menggantinya hanya staf lewat dashboard
 * (`POST /api/dashboard/drivers/{id}/photo`). `POST`/`DELETE` di sini tidak dihapus dari rute
 * — keduanya tetap ada supaya aplikasi versi lama mendapat penjelasan yang jelas, bukan
 * `404` yang membuatnya mencoba lagi tanpa henti.
 *
 * `GET` hanya berarti di pengembangan: kalau bucket punya alamat publik
 * (`CHAT_IMAGE_PUBLIC_BASE_URL`), `driverPhotoUrl` mengirim tautan bucket dan permintaan tidak
 * pernah sampai ke sini. Saat alamat publik belum diisi, inilah satu-satunya jalan foto itu
 * terlihat. Karena pemanggilnya sendiri yang menentukan fotonya, tidak ada id di jalurnya —
 * "foto saya" adalah satu-satunya arti yang mungkin, dan tidak ada cara menebak foto orang.
 */

/** Penolakan yang sama untuk kedua aksi tulis: satu tempat, satu alasan. */
function photoManagedByStaff(): AppError {
  return new AppError(
    'DRIVER_PHOTO_ADMIN_ONLY',
    403,
    'Foto profil diatur admin. Hubungi admin kalau fotonya perlu diganti.',
  );
}

export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  throw photoManagedByStaff();
};

export const DELETE: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  throw photoManagedByStaff();
};

export const GET: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const asset = await getDriverPhotoAsset(driver.driverId);
  if (!asset) throw notFound('Foto profil belum diunggah.');

  const object = await readDriverAsset(asset.key);
  if (!object) throw notFound('Foto profil tidak ditemukan.');

  return new Response(object.body, {
    status: 200,
    headers: {
      'content-type': asset.mime,
      'content-length': String(object.size),
      // Isinya tidak berubah selama kuncinya sama (unggahan berikutnya memakai kunci baru),
      // tetapi tetap hanya boleh tersimpan di perangkat pemiliknya.
      'cache-control': 'private, max-age=31536000, immutable',
    },
  });
};
