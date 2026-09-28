import type { APIRoute } from 'astro';

import { requireStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { isAppError } from '@/lib/http/errors';
import { formRedirect, readForm } from '@/lib/http/form';
import { getClientIp } from '@/lib/http/request';
import { logger } from '@/lib/logging';
import { driverDocumentDecisionSchema, driverStatusActionSchema } from '@/schemas/drivers';
import { recordAudit } from '@/server/audit.service';
import { setDriverStatus, verifyDriverDocument } from '@/server/driver.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireStaff(locals);
  const driverId = params.id;
  const redirectTo = `/dashboard/drivers/${driverId}`;

  if (!driverId) return formRedirect(request, '/dashboard/drivers', 'error', 'NOT_FOUND');

  const values = await readForm(request);
  const action = values.action ?? '';
  const ip = getClientIp(request);

  try {
    if (action === 'document') {
      assertPermission(staff.role, 'driver:verify_document');
      const input = driverDocumentDecisionSchema.parse({
        kind: values.kind ?? '',
        decision: values.decision ?? '',
        ...(values.rejection_reason ? { rejection_reason: values.rejection_reason } : {}),
      });

      await verifyDriverDocument({
        staff,
        driverId,
        kind: input.kind,
        approved: input.decision === 'approve',
        rejectionReason: input.rejection_reason,
        ip,
      });

      return formRedirect(
        request,
        redirectTo,
        'success',
        input.decision === 'approve' ? 'driver.document_verified' : 'driver.document_rejected',
      );
    }

    if (action === 'status') {
      assertPermission(staff.role, 'driver:suspend');
      const input = driverStatusActionSchema.parse({
        action: values.status_action ?? '',
        ...(values.reason ? { reason: values.reason } : {}),
      });

      await setDriverStatus({
        staff,
        driverId,
        action: input.action,
        reason: input.reason,
        ip,
      });

      return formRedirect(
        request,
        redirectTo,
        'success',
        input.action === 'suspend' ? 'driver.suspended' : 'driver.activated',
      );
    }

    return formRedirect(request, redirectTo, 'error', 'VALIDATION_ERROR');
  } catch (error) {
    if (!isAppError(error)) throw error;

    if (error.code === 'FORBIDDEN') {
      await recordAudit({
        staffUserId: staff.id,
        action: 'permission.denied',
        entityType: 'driver',
        entityId: driverId,
        after: { action, reason: 'izin ditolak pada aksi driver' },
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
