import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { recordAudit } from '@/server/audit.service';
import { syncDriverTopUp, type DriverTopUpSettlement } from '@/server/driver-topup.service';

export const prerender = false;

/** Tiap hasil sinkronisasi punya pesannya sendiri — tindak lanjutnya berbeda-beda. */
const FLASH_BY_OUTCOME: Record<DriverTopUpSettlement['outcome'], string> = {
  credited: 'driver.topup_credited',
  already_settled: 'driver.topup_already_settled',
  expired: 'driver.topup_expired',
  failed: 'driver.topup_failed',
  ignored: 'driver.topup_synced',
};

/**
 * Aksi "Sinkronkan" pada satu niat top up.
 *
 * Formnya tanpa isian: yang dipilih staf adalah barisnya, dan idnya sudah ada di URL.
 */
export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const topUpId = params.id;
  const redirectTo = '/dashboard/topups';

  if (!topUpId) return formRedirect(request, redirectTo, 'error', 'NOT_FOUND');

  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'topup:manage');

    const result = await syncDriverTopUp({ id: topUpId });

    await recordAudit({
      staffUserId: staff.id,
      action: 'driver.topup_sync',
      entityType: 'driver_topup_intent',
      entityId: topUpId,
      before: { status: 'pending' },
      after: {
        status: result.intent.status,
        outcome: result.outcome,
        amount: result.intent.amount,
        driver_id: result.intent.driver_id,
        balance: result.balance ?? null,
      },
      ip,
    });

    return formRedirect(request, redirectTo, 'success', FLASH_BY_OUTCOME[result.outcome]);
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'driver_topup_intent',
        entityId: topUpId,
        after: { action: 'sync', reason: 'izin topup:manage ditolak' },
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
