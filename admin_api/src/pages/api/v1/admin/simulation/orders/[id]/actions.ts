import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { simulationActionSchema } from '@/schemas/simulation';
import {
  assignSimulationDriver,
  cancelSimulation,
  completeSimulation,
  confirmSimulationPickup,
  moveSimulationDriver,
} from '@/server/simulation.service';

export const prerender = false;

/**
 * Semua langkah simulasi (2–6) lewat satu endpoint, dibedakan oleh field `action`.
 *
 * Alasan digabung: setiap aksi memerlukan izin, sesi staf, dan bentuk error yang sama —
 * memecahnya jadi lima berkas hanya menggandakan pagar tanpa menambah keamanan. Yang
 * benar-benar berbeda antar-aksi tetap dipisahkan di service, karena aturan tiap langkah
 * (mis. urutan transisi) memang tidak boleh diulang di lapisan HTTP.
 */
export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'simulation:run');

  const orderId = params.id ?? '';
  const body = await readJsonBody(request);
  const input = parseWithSchema(simulationActionSchema, body);
  const ip = getClientIp(request);

  switch (input.action) {
    case 'assign_driver':
      return ok(
        await assignSimulationDriver({
          staff,
          orderId,
          driverId: input.driver_id,
          position: input.position,
          ip,
        }),
      );

    case 'move': {
      // Mesin simulasi di browser mengirim posisi sekali per detik; batasnya longgar tapi
      // tetap ada supaya loop yang salah tidak bisa membanjiri server.
      await enforceRateLimit({
        bucket: `simulation:move:${orderId}`,
        limit: 300,
        windowSeconds: 60,
      });
      return ok(await moveSimulationDriver({ orderId, position: input.position }));
    }

    case 'pickup':
      return ok(await confirmSimulationPickup({ orderId, staffId: staff.id, ip }));

    case 'complete':
      return ok(await completeSimulation({ orderId, staffId: staff.id, ip }));

    case 'cancel':
      return ok(await cancelSimulation({ staff, orderId, reason: input.reason, ip }));
  }
};
