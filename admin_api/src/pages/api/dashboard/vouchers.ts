import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { createVoucherSchema } from '@/schemas/vouchers';
import { recordAudit } from '@/server/audit.service';
import { createVoucher } from '@/server/voucher.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, locals }) => {
  const staff = requireStaff(locals);
  const redirectTo = '/dashboard/vouchers';
  const values = await readForm(request);
  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'voucher:create');

    const input = createVoucherSchema.parse({
      code: values.code ?? '',
      description: values.description ?? '',
      type: values.type ?? '',
      value: values.value ?? '',
      min_fare: values.min_fare ?? '0',
      quota: values.quota ?? '',
      starts_at: values.starts_at ?? '',
      ends_at: values.ends_at ?? '',
      is_active: values.is_active ?? 'true',
      ...(values.max_discount ? { max_discount: values.max_discount } : {}),
    });

    const voucher = await createVoucher({
      code: input.code,
      description: input.description,
      type: input.type,
      value: input.value,
      maxDiscount: input.max_discount ?? null,
      minFare: input.min_fare,
      quota: input.quota,
      startsAt: input.starts_at,
      endsAt: input.ends_at,
      isActive: input.is_active,
    });

    await recordAudit({
      staffUserId: staff.id,
      action: 'voucher.create',
      entityType: 'voucher',
      entityId: voucher.id,
      after: {
        code: voucher.code,
        type: voucher.type,
        value: voucher.value,
        quota: voucher.quota,
      },
      ip,
    });

    return formRedirect(request, redirectTo, 'success', 'voucher.created');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'voucher',
        after: { action: 'create', reason: 'izin ditolak membuat voucher' },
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
