import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { recordAudit } from '@/server/audit.service';
import {
  syncCustomerTopUp,
  type CustomerTopUpSettlement,
} from '@/server/customer-topup.service';

export const prerender = false;

/** Tiap hasil sinkronisasi punya pesannya sendiri — tindak lanjutnya berbeda-beda. */
const FLASH_BY_OUTCOME: Record<CustomerTopUpSettlement['outcome'], string> = {
  credited: 'customer.topup_credited',
  already_settled: 'customer.topup_already_settled',
  expired: 'customer.topup_expired',
  failed: 'customer.topup_failed',
  ignored: 'customer.topup_synced',
};

/**
 * Aksi "Sinkronkan" pada satu niat top up penumpang.
 *
 * Kembar dengan `api/dashboard/topups/[id].ts` milik driver: formnya tanpa isian, idnya sudah
 * ada di URL, dan status diambil dari gateway lewat jalur settlement yang sama dengan
 * notifikasi sungguhan. Tab di `/dashboard/topups` yang menentukan endpoint mana yang dipakai.
 */
export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const topUpId = params.id;
  const redirectTo = '/dashboard/topups?kind=customer';

  if (!topUpId) return formRedirect(request, redirectTo, 'error', 'NOT_FOUND');

  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'topup:manage');

    const result = await syncCustomerTopUp({ id: topUpId });

    await recordAudit({
      staffUserId: staff.id,
      action: 'customer.topup_sync',
      entityType: 'customer_topup_intent',
      entityId: topUpId,
      before: { status: 'pending' },
      after: {
        status: result.intent.status,
        outcome: result.outcome,
        amount: result.intent.amount,
        user_id: result.intent.user_id,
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
        entityType: 'customer_topup_intent',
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
