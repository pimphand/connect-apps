import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { assignOrderSchema, cancelOrderSchema, orderNoteSchema } from '@/schemas/orders';
import { recordAudit } from '@/server/audit.service';
import { addOrderNote, assignDriverToOrder, cancelOrderByStaff } from '@/server/order.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const orderId = params.id;
  const redirectTo = `/dashboard/orders/${orderId}`;

  if (!orderId) return formRedirect(request, '/dashboard/orders', 'error', 'NOT_FOUND');

  const values = await readForm(request);
  const action = values.action ?? '';
  const ip = getClientIp(request);

  try {
    if (action === 'assign') {
      assertPermission(staff.role, 'order:assign');
      const input = assignOrderSchema.parse({ driver_id: values.driver_id ?? '' });
      await assignDriverToOrder({ staff, orderId, driverId: input.driver_id, ip });

      return formRedirect(request, redirectTo, 'success', 'order.assigned');
    }

    if (action === 'cancel') {
      assertPermission(staff.role, 'order:cancel');
      const input = cancelOrderSchema.parse({ reason: values.reason ?? '' });
      await cancelOrderByStaff({ staff, orderId, reason: input.reason, ip });

      return formRedirect(request, redirectTo, 'success', 'order.cancelled');
    }

    if (action === 'note') {
      assertPermission(staff.role, 'order:note');
      const input = orderNoteSchema.parse({ body: values.body ?? '' });
      await addOrderNote({ staff, orderId, body: input.body, ip });

      return formRedirect(request, redirectTo, 'success', 'order.note');
    }

    return formRedirect(request, redirectTo, 'error', 'VALIDATION_ERROR');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'order',
        entityId: orderId,
        after: { action, reason: 'izin ditolak pada aksi order' },
        ip,
      });
    }

    logger.warn('dashboard_action_rejected', {
      route: redirectTo,
      action,
      status: error.status,
      code: error.code,
      actor_type: 'staff',
      actor_id: staff.id,
    });

    return formRedirect(request, redirectTo, 'error', error.code);
  }
};