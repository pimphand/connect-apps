import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { offerWindowSchema } from '@/schemas/admin';
import { recordAudit } from '@/server/audit.service';
import { setOfferWindowSeconds } from '@/server/settings.service';

export const prerender = false;

const REDIRECT_TO = '/dashboard/settings';

export const POST: APIRoute = async ({ request, locals }) => {
  const staff = requireStaff(locals);
  const values = await readForm(request);
  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'settings:update');

    const { window_seconds: seconds } = offerWindowSchema.parse({
      window_seconds: values.window_seconds ?? '',
    });

    // Audit ditulis di dalam service supaya nilai lama → baru dan pelakunya satu tempat,
    // tidak bisa tertinggal oleh pemanggil yang lupa.
    await setOfferWindowSeconds({ seconds, actorId: staff.id, ip });

    return formRedirect(request, REDIRECT_TO, 'success', 'settings.window_updated');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'offer_settings',
        after: { action: 'update', reason: 'izin ubah lama waktu tawaran ditolak' },
        ip,
      });
    }

    logger.warn('dashboard_action_rejected', {
      route: REDIRECT_TO,
      status: error.status,
      code: error.code,
      actor_type: 'staff',
      actor_id: staff.id,
    });

    return formRedirect(request, REDIRECT_TO, 'error', error.code);
  }
};
