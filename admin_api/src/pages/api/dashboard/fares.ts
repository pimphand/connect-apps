import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { fareConfigSchema } from '@/schemas/admin';
import { recordAudit } from '@/server/audit.service';
import { insertFareConfig } from '@/server/fare.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, locals }) => {
  const staff = requireStaff(locals);
  const redirectTo = '/dashboard/settings';
  const values = await readForm(request);
  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'fare:update');

    const input = fareConfigSchema.parse({
      service_type: values.service_type ?? '',
      base_fare: values.base_fare ?? '',
      per_km: values.per_km ?? '',
      min_fare: values.min_fare ?? '',
      platform_fee: values.platform_fee ?? '',
      effective_from: values.effective_from ?? '',
    });

    const created = await insertFareConfig({
      serviceType: input.service_type,
      baseFare: input.base_fare,
      perKm: input.per_km,
      minFare: input.min_fare,
      platformFee: input.platform_fee,
      effectiveFrom: input.effective_from,
    });

    await recordAudit({
      staffUserId: staff.id,
      action: 'fare.update',
      entityType: 'fare_config',
      entityId: created.id,
      after: created.after,
      ip,
    });

    return formRedirect(request, redirectTo, 'success', 'fare.created');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'fare_config',
        after: { action: 'create', reason: 'izin ubah tarif ditolak' },
        ip,
      });
    }

    logger.warn('dashboard_action_rejected', {
      route: redirectTo,
      status: error.status,
      code: error.code,
      actor_type: 'staff',
      actor_id: staff.id,
    });

    return formRedirect(request, redirectTo, 'error', error.code);
  }
};
