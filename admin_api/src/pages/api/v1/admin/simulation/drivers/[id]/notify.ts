import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema } from '@/lib/http/validate';
import { simulationDriverParamSchema } from '@/schemas/simulation';
import { sendSimulationTestPush } from '@/server/simulation.service';

export const prerender = false;

/**
 * Mengirim satu notifikasi percobaan ke perangkat seorang driver.
 *
 * Tanpa ini, satu-satunya cara menguji notifikasi adalah menunggu order baru muncul sambil
 * menebak apakah yang gagal itu kredensial FCM, pendaftaran perangkat, izin notifikasi, atau
 * pengirimannya. Balasan endpoint ini memisahkan sebab-sebab itu
 * (`configured` / `device_count` / `delivered`), dan halaman `/simulasi` menerjemahkannya jadi
 * petunjuk untuk staf.
 */
export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const { id } = parseWithSchema(simulationDriverParamSchema, { id: params.id ?? '' });

  return ok(
    await sendSimulationTestPush({
      staffId: staff.id,
      driverId: id,
      ip: getClientIp(request),
    }),
  );
};
