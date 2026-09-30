import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { readMultipartFile } from '@/lib/http/upload';
import { parseWithSchema } from '@/lib/http/validate';
import { orderIdParamSchema } from '@/schemas/orders';
import { chatViewerFrom } from '@/server/chat-viewer';
import { sendOrderImageMessage } from '@/server/chat.service';
import { CHAT_IMAGE_MAX_BYTES } from '@/types/chat';

export const prerender = false;

/**
 * Unggah gambar ke percakapan, `multipart/form-data` dengan field `image`.
 *
 * Alasannya berdiri sendiri, bukan `POST /messages` dengan badan berbeda: jalur ini punya
 * batas ukuran, media type, dan durasi sendiri, dan mencampurnya ke endpoint JSON akan
 * membuat `readJsonBody` (batas 64 KB) dan pembacaan berkas saling bertabrakan di satu
 * handler. Kontraknya tetap sama: pesan yang dihasilkan masuk ke percakapan yang sama, dan
 * disiarkan lewat event `chat.message` yang sama.
 *
 * Syarat boleh-mengirim (ada driver, perjalanan belum selesai), kuota kirim, dan aturan
 * kepemilikan order **tidak** diduplikasi di sini — semuanya lewat `sendOrderImageMessage`,
 * jadi tidak ada versi kedua yang bisa menyimpang dari aturan chat.
 */
export const POST: APIRoute = async ({ request, params }) => {
  const viewer = await chatViewerFrom(request);
  if (viewer instanceof Response) return viewer;

  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });
  const file = await readMultipartFile(request, 'image', CHAT_IMAGE_MAX_BYTES);

  const message = await sendOrderImageMessage({ orderId: id, viewer, bytes: file.bytes });

  return ok(message, 201);
};
