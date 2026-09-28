import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { refundSchema } from '@/schemas/payments';
import { recordAudit } from '@/server/audit.service';
import { refundPayment } from '@/server/payment.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const paymentId = params.id;
  const redirectTo = '/dashboard/payments';

  if (!paymentId) return formRedirect(request, redirectTo, 'error', 'NOT_FOUND');

  const values = await readForm(request);
  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'refund:approve');

    const input = refundSchema.parse({
      payment_id: paymentId,
      reason: values.reason ?? '',
      ...(values.amount ? { amount: values.amount } : {}),
    });

    const { before, after } = await refundPayment({
      paymentId: input.payment_id,
      amount: input.amount ?? null,
      reason: input.reason,
      staffUserId: staff.id,
    });

    await recordAudit({
      staffUserId: staff.id,
      action: 'payment.refund',
      entityType: 'payment',
      entityId: after.id,
      before: { status: before.status, amount: before.amount },
      after: { status: after.status, refund_amount: after.refund_amount, reason: input.reason },
      ip,
    });

    return formRedirect(request, redirectTo, 'success', 'payment.refunded');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'payment',
        entityId: paymentId,
        after: { action: 'refund', reason: 'izin refund ditolak' },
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
