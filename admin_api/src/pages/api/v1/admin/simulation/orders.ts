import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { simulationCreateSchema } from '@/schemas/simulation';
import { createSimulationOrder } from '@/server/simulation.service';

export const prerender = false;

/**
 * Langkah 1 flow simulasi: membuat permintaan perjalanan atas nama penumpang.
 *
 * Body-nya sama dengan `POST /api/v1/orders` (tarif tetap dihitung server, voucher
 * divalidasi, satu order aktif per penumpang), hanya saja pelakunya staf dan pembatasan
 * laju penumpang tidak berlaku.
 */
export const POST: APIRoute = async ({ request, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const body = await readJsonBody(request);
  const input = parseWithSchema(simulationCreateSchema, body);

  const state = await createSimulationOrder({
    staff,
    order: {
      customerId: input.customer_id,
      serviceType: input.service_type,
      pickup: input.pickup,
      drop: input.drop,
      paymentMethod: input.payment_method,
      voucherCode: input.voucher_code,
    },
    ip: getClientIp(request),
  });

  return ok(state, 201);
};
