import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getSimulationState } from '@/server/simulation.service';

export const prerender = false;

/**
 * Snapshot satu simulasi: order + riwayatnya, tahap & langkah yang sedang berjalan,
 * geometri rute yang sedang dipakai, posisi driver, dan perhitungan uangnya.
 *
 * Dipanggil saat halaman dibuka, setelah setiap aksi, dan setiap 5 detik sebagai
 * **cadangan** kalau kanal realtime tidak tersedia — jadi peta tetap hidup walau
 * WebSocket gagal (lihat docs/realtime_channel.md).
 */
export const GET: APIRoute = async ({ params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  return ok(await getSimulationState(params.id ?? ''));
};
