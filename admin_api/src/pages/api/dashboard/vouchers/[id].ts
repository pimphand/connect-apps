import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError, validationError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { updateVoucherSchema } from '@/schemas/vouchers';
import { recordAudit } from '@/server/audit.service';
import { updateVoucher } from '@/server/voucher.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const voucherId = params.id;
  const redirectTo = '/dashboard/vouchers';

  if (!voucherId) return formRedirect(request, redirectTo, 'error', 'NOT_FOUND');

  const values = await readForm(request);
  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'voucher:update');

    const parsed = updateVoucherSchema.safeParse({
      id: voucherId,
      ...(values.description ? { description: values.description } : {}),
      ...(values.value ? { value: values.value } : {}),
      ...(values.min_fare ? { min_fare: values.min_fare } : {}),
      ...(values.quota ? { quota: values.quota } : {}),
      ...(values.is_active ? { is_active: values.is_active } : {}),
    });

    if (!parsed.success) throw validationError();

    const { before, after } = await updateVoucher(voucherId, {
      ...(parsed.data.description !== undefined ? { description: parsed.data.description } : {}),
      ...(parsed.data.value !== undefined ? { value: parsed.data.value } : {}),
      ...(parsed.data.min_fare !== undefined ? { minFare: parsed.data.min_fare } : {}),
      ...(parsed.data.quota !== undefined ? { quota: parsed.data.quota } : {}),
      ...(parsed.data.is_active !== undefined ? { isActive: parsed.data.is_active } : {}),
    });

    await recordAudit({
      staffUserId: staff.id,
      action: 'voucher.update',
      entityType: 'voucher',
      entityId: after.id,
      before: { is_active: before.is_active, quota: before.quota, value: before.value },
      after: { is_active: after.is_active, quota: after.quota, value: after.value },
      ip,
    });

    return formRedirect(request, redirectTo, 'success', 'voucher.updated');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'voucher',
        entityId: voucherId,
        after: { action: 'update', reason: 'izin ditolak mengubah voucher' },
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
