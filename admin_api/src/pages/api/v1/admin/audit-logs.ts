import type { APIRoute } from 'astro';

import { requireActiveStaff } from '@/lib/auth/guard';
import { assertPermission } from '@/lib/auth/rbac';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { auditLogQuerySchema } from '@/schemas/admin';
import { listAuditLogs } from '@/server/audit.service';

export const prerender = false;

export const GET: APIRoute = async ({ url, locals }) => {
  const staff = requireActiveStaff(locals);
  assertPermission(staff.role, 'audit:read');

  const input = parseWithSchema(auditLogQuerySchema, readSearchParams(url));
  const page = await listAuditLogs({
    action: input.action,
    entityType: input.entity_type,
    cursor: input.cursor,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
