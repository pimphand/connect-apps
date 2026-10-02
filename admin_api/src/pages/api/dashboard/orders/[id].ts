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
import { createOrderPaymentLink } from '@/server/payment.service';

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

    if (action === 'payment_link') {
      // Membuat tagihan nyata di gateway adalah urusan uang, bukan urusan order: izinnya
      // `payment:*` (finance/admin), bukan `order:*` milik ops.
      assertPermission(staff.role, 'payment:link');
      const paymentUrl = await createOrderPaymentLink(orderId);

      await recordAudit({
        staffUserId: staff.id,
        action: 'order.payment_link',
        entityType: 'order',
        entityId: orderId,
        // Tautannya sendiri tidak dicatat: ia memuat token Snap yang masih bisa dibayar, dan
        // audit log dibaca lebih banyak orang daripada halaman order. Faktanya yang dicatat.
        after: { payment_url_saved: true },
        ip,
      });

      logger.info('order_payment_link_created', {
        route: redirectTo,
        order_id: orderId,
        // Panjangnya saja, bukan URL-nya: cukup untuk membuktikan tautannya terbentuk.
        url_length: paymentUrl.length,
      });

      return formRedirect(request, redirectTo, 'success', 'order.payment_link');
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