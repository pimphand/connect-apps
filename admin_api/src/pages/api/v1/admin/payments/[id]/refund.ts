import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { refundSchema } from '@/schemas/payments';
import { recordAudit } from '@/server/audit.service';
import { refundPayment } from '@/server/payment.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'refund:approve');

  const body = await readJsonBody(request);
  const input = parseWithSchema(refundSchema, {
    payment_id: params.id ?? '',
    ...(body as Record<string, unknown>),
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
    ip: getClientIp(request),
  });

  return ok(after);
};
