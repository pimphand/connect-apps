import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverStatusActionSchema } from '@/schemas/drivers';
import { setDriverStatus } from '@/server/driver.service';

export const prerender = false;

export const POST: APIRoute = async ({ request, params, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'driver:suspend');

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverStatusActionSchema, body);

  const driver = await setDriverStatus({
    staff,
    driverId: params.id ?? '',
    action: input.action,
    reason: input.reason,
    ip: getClientIp(request),
  });

  return ok(driver);
};
