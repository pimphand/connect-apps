import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { ok, okList } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody, readSearchParams } from '@/lib/http/validate';
import { createVoucherSchema, voucherListQuerySchema } from '@/schemas/vouchers';
import { recordAudit } from '@/server/audit.service';
import { createVoucher, listVouchers } from '@/server/voucher.service';

export const prerender = false;

export const GET: APIRoute = async ({ url, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'voucher:read');

  const input = parseWithSchema(voucherListQuerySchema, readSearchParams(url));
  const page = await listVouchers({
    isActive: input.active,
    search: input.search,
    cursor: input.cursor,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};

export const POST: APIRoute = async ({ request, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'voucher:create');

  const body = await readJsonBody(request);
  const input = parseWithSchema(createVoucherSchema, body);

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
    after: { code: voucher.code, type: voucher.type, value: voucher.value, quota: voucher.quota },
    ip: getClientIp(request),
  });

  return ok(voucher, 201);
};
