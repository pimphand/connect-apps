import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverDocumentDecisionSchema } from '@/schemas/drivers';
import { verifyDriverDocument } from '@/server/driver.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'driver:verify_document');

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverDocumentDecisionSchema, body);

  const driver = await verifyDriverDocument({
    staff,
    driverId: params.id ?? '',
    kind: input.kind,
    approved: input.decision === 'approve',
    rejectionReason: input.rejection_reason,
    ip: getClientIp(request),
  });

  return ok(driver);
};
