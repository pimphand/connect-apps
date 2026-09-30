import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { readMultipartFile } from '@/lib/http/upload';
import { parseWithSchema } from '@/lib/http/validate';
import { orderIdParamSchema } from '@/schemas/orders';
import { sendSimulationImage } from '@/server/simulation.service';
import { CHAT_IMAGE_MAX_BYTES } from '@/types/chat';

export const prerender = false;

/**
 * Unggah gambar dari panel chat halaman `/simulasi` — pasangan
 * `POST /api/v1/orders/{id}/messages/image` untuk operator.
 *
 * Identitasnya dari sesi staf (`simulation:run`), tetapi pesannya tetap dikirim **atas nama
 * driver yang ditugaskan** supaya layar penumpang menampilkan lawan bicara yang benar; jejak
 * operatornya ada di audit log (`order.simulate_message` dengan `kind: image`).
 */
export const POST: APIRoute = async ({ locals, params, request }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });
  const file = await readMultipartFile(request, 'image', CHAT_IMAGE_MAX_BYTES);

  const message = await sendSimulationImage({
    orderId: id,
    staffId: staff.id,
    bytes: file.bytes,
    ip: getClientIp(request),
  });

  return ok(message, 201);
};
