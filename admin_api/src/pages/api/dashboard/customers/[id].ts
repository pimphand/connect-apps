import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { customerBlockSchema } from '@/schemas/customers';
import { recordAudit } from '@/server/audit.service';
import { setCustomerBlocked } from '@/server/customer.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const userId = params.id;
  const redirectTo = `/dashboard/customers/${userId}`;

  if (!userId) return formRedirect(request, '/dashboard/customers', 'error', 'NOT_FOUND');

  const values = await readForm(request);
  const ip = getClientIp(request);

  try {
    assertPermission(staff.role, 'user:block');

    const input = customerBlockSchema.parse({
      action: values.action ?? '',
      ...(values.reason ? { reason: values.reason } : {}),
    });

    await setCustomerBlocked({
      staff,
      userId,
      blocked: input.action === 'block',
      reason: input.reason,
      ip,
    });

    return formRedirect(
      request,
      redirectTo,
      'success',
      input.action === 'block' ? 'customer.blocked' : 'customer.unblocked',
    );
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'user',
        entityId: userId,
        after: { action: values.action ?? 'unknown', reason: 'izin ditolak pada aksi penumpang' },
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
