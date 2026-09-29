import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema } from '@/lib/http/validate';
import { orderIdParamSchema } from '@/schemas/orders';
import { attachSimulationRequest } from '@/server/simulation.service';

export const prerender = false;

/**
 * Langkah 1 simulasi: mengambil satu permintaan penumpang dari aplikasi mobile.
 *
 * Validasi ada di service, bukan hanya di UI — permintaan yang sudah punya driver atau
 * sudah selesai tidak bisa diambil kembali, sehingga dua staf yang membuka halaman
 * bersamaan tidak bisa menjalankan order yang sama. Pengambilan ini tercatat di audit log
 * (`order.simulate_attach`) sebagai jejak siapa yang menyalakan simulasi untuk order nyata.
 */
export const POST: APIRoute = async ({ params, locals, request }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const { id } = parseWithSchema(orderIdParamSchema, { id: params.id ?? '' });

  return ok(
    await attachSimulationRequest({
      staffId: staff.id,
      orderId: id,
      ip: getClientIp(request),
    }),
  );
};
