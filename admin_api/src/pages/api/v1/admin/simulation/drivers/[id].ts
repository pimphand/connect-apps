import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { simulationDriverParamSchema, simulationDriverUpdateSchema } from '@/schemas/simulation';
import { updateSimulationDriver } from '@/server/simulation.service';

export const prerender = false;

/**
 * Menyiapkan armada di halaman `/simulasi`: mengonlinekan/mematikan seorang driver dan/atau
 * memindahkan posisi terakhirnya — tanpa perlu membuat order.
 *
 * Peta simulasi menampilkan **semua** driver beserta lingkaran radius tawarannya, jadi staf
 * perlu bisa menyatakan siapa yang online dan menempatkan mereka di titik tertentu. Perubahan
 * ini memakai jalur produksi yang sama dengan aplikasi driver (`recordDriverLocation` untuk
 * posisi, `setDriverAvailability` untuk status online), sehingga driver yang dinyalakan dari
 * sini benar-benar ikut penawaran order, bukan sekadar hiasan peta. Setiap perubahan tercatat
 * di audit log (`driver.simulate_state`) dengan nilai sebelum → sesudah.
 */
export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const { id } = parseWithSchema(simulationDriverParamSchema, { id: params.id ?? '' });
  const body = await readJsonBody(request);
  const input = parseWithSchema(simulationDriverUpdateSchema, body);

  return ok(
    await updateSimulationDriver({
      staffId: staff.id,
      driverId: id,
      isOnline: input.is_online,
      position: input.position,
      ip: getClientIp(request),
    }),
  );
};
