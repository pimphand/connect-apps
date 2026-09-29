import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getSimulationOptions } from '@/server/simulation.service';

export const prerender = false;

/**
 * Pilihan yang dibutuhkan halaman `/simulasi`: penumpang (beserta saldonya), driver aktif
 * (beserta saldo & posisi terakhir), dan titik pangkal peta.
 *
 * Titik pangkal diambil dari data (posisi driver terakhir → titik jemput order terbaru →
 * cadangan), bukan dari kota yang dipaku di kode — peta harus mengikuti data, bukan
 * sebaliknya.
 */
export const GET: APIRoute = async ({ locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  return ok(await getSimulationOptions());
};
