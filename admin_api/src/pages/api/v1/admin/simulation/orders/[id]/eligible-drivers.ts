import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { listEligibleDriversForSimulationOrder } from '@/server/simulation.service';

export const prerender = false;

/**
 * Daftar driver yang **bisa mengambil** sebuah pesanan, untuk halaman `/simulasi`.
 *
 * Dihitung di server memakai aturan yang sama dengan `driverAcceptOrder` (jarak radius aktif,
 * posisi diketahui & tidak basi, driver aktif) — bukan tebakan dari sisi klien. Di halaman,
 * hasilnya menandai tiap driver di panel armada begitu sebuah pesanan masuk, sehingga staf
 * langsung tahu siapa yang layak sebelum menugaskan.
 */
export const GET: APIRoute = async ({ params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  return ok(await listEligibleDriversForSimulationOrder(params.id ?? ''));
};
