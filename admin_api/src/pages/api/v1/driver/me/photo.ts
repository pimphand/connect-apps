import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { notFound } from '@/lib/http/errors';
import { ok } from '@/lib/http/envelope';
import { readMultipartFile } from '@/lib/http/upload';
import { readDriverAsset } from '@/server/driver-asset.service';
import { getDriverPhotoAsset, removeDriverPhoto, updateDriverPhoto } from '@/server/driver.service';
import { DRIVER_PHOTO_MAX_BYTES } from '@/types/drivers';

export const prerender = false;

/**
 * Foto profil driver. Satu jalur untuk ketiga aksinya karena objeknya memang satu:
 *
 * - `POST` (`multipart/form-data`, field `photo`) mengganti foto;
 * - `DELETE` menghapusnya, dan aplikasi kembali menampilkan avatar bawaan;
 * - `GET` menyajikan isinya.
 *
 * `GET` hanya berarti di pengembangan: kalau bucket punya alamat publik
 * (`CHAT_IMAGE_PUBLIC_BASE_URL`), `driverPhotoUrl` mengirim tautan bucket dan permintaan tidak
 * pernah sampai ke sini. Saat alamat publik belum diisi, inilah satu-satunya jalan foto itu
 * terlihat. Karena pemanggilnya sendiri yang menentukan fotonya, tidak ada id di jalurnya —
 * "foto saya" adalah satu-satunya arti yang mungkin, dan tidak ada cara menebak foto orang.
 */
export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const file = await readMultipartFile(request, 'photo', DRIVER_PHOTO_MAX_BYTES);

  return ok(await updateDriverPhoto({ driverId: driver.driverId, bytes: file.bytes }));
};

export const DELETE: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  return ok(await removeDriverPhoto(driver.driverId));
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
