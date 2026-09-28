import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { fareConfigSchema } from '@/schemas/admin';
import { recordAudit } from '@/server/audit.service';
import { insertFareConfig, listFareConfigs } from '@/server/fare.service';

export const prerender = false;

export const GET: APIRoute = async ({ locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'fare:read');

  return ok(await listFareConfigs());
};

export const PATCH: APIRoute = async ({ request, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'fare:update');

  const body = await readJsonBody(request);
  const input = parseWithSchema(fareConfigSchema, body);

  const created = await insertFareConfig({
    serviceType: input.service_type,
    baseFare: input.base_fare,
    perKm: input.per_km,
    minFare: input.min_fare,
    platformFee: input.platform_fee,
    effectiveFrom: input.effective_from,
  });

  await recordAudit({
    staffUserId: staff.id,
    action: 'fare.update',
    entityType: 'fare_config',
    entityId: created.id,
    after: created.after,
    ip: getClientIp(request),
  });

  return ok(created.after);
};
