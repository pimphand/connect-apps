import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { simulationTopUpSchema } from '@/schemas/simulation';
import { topUpSimulationWallet } from '@/server/simulation.service';

export const prerender = false;

/**
 * Top up manual dari halaman simulasi.
 *
 * Diperlukan karena aturan produknya "tolak, driver harus top up dulu": order tunai
 * dengan saldo kurang memang ditolak (`DRIVER_BALANCE_INSUFFICIENT`), jadi harus ada
 * jalan sah untuk mengisi saldo — di sini, dengan jejak di audit log. Saldo penumpang
 * juga bisa diisi supaya skenario ConnectPay bisa dicoba.
 */
export const POST: APIRoute = async ({ request, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const body = await readJsonBody(request);
  const input = parseWithSchema(simulationTopUpSchema, body);

  return ok(
    await topUpSimulationWallet({
      staffId: staff.id,
      target: input.target,
      id: input.id,
      amount: input.amount,
      ip: getClientIp(request),
    }),
  );
};
