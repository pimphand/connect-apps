import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { notFound } from '@/lib/http/errors';
import { parseWithSchema } from '@/lib/http/validate';
import { orderIdParamSchema } from '@/schemas/orders';
import { readChatImage } from '@/server/chat-image.service';
import { chatViewerFrom } from '@/server/chat-viewer';
import { getOrderMessageImage } from '@/server/chat.service';
import { getSimulationMessageImage } from '@/server/simulation.service';

export const prerender = false;

/**
 * Menyajikan isi berkas gambar satu pesan **setelah** hak akses diperiksa.
 *
 * Bawaannya berkas dibaca dari disk server dan dikirim lewat jalur ini, karena hanya
 * endpoint inilah yang memeriksa hak akses. Kalau `CHAT_IMAGE_PUBLIC_BASE_URL` diisi (mis.
 * Nginx/CDN yang menyajikan volume unggahan), klien menerima URL itu dan proses Node tidak
 * ikut bekerja untuk berkasnya. Mengosongkan variabel tersebut mengembalikan seluruh
 * percakapan hanya bisa dibaca pemiliknya, tanpa mengubah kontrak klien.
 *
 * Ada **dua** jalur identitas, dan keduanya tidak mungkin bentrok:
 *
 * - aplikasi penumpang/driver mengirim `Authorization: Bearer …` (token realm masing-masing);
 * - halaman `/simulasi` hanya punya sesi cookie staf — browser memang tidak pernah memegang
 *   bearer token. Peran stafnya diperiksa lewat `order:read`, izin yang sudah dipakai
 *   dashboard untuk membaca order mana pun; jadi ini tidak membuka data baru, hanya
 *   menyajikan berkas yang datanya (pesannya) sudah boleh ia baca.
 */
export const GET: APIRoute = async ({ locals, request, params }) => {
  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });
  const messageId = params.messageId ?? '';

  const authorization = (request.headers.get('authorization') ?? '').toLowerCase();

  let image: { key: string; mime: string };

  if (authorization.startsWith('bearer ')) {
    const viewer = await chatViewerFrom(request);
    if (viewer instanceof Response) return viewer;

    image = await getOrderMessageImage({ orderId: id, viewer, messageId });
  } else {
    const staff = requireActiveStaff(locals);
    assertPermission(staff.role, 'order:read');

    image = await getSimulationMessageImage({ orderId: id, messageId });
  }

  const object = await readChatImage(image.key);
  if (!object) throw notFound('Gambar tidak ditemukan.');

  return new Response(object.body, {
    status: 200,
    headers: {
      'content-type': image.mime,
      'content-length': String(object.size),
      // Isi objek tidak pernah berubah (kuncinya unik per pesan), tetapi responsnya hanya
      // boleh disimpan di perangkat pemiliknya — bukan di cache bersama.
      'cache-control': 'private, max-age=31536000, immutable',
    },
  });
};
