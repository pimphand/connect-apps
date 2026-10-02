import { desc, eq, type SQL } from 'drizzle-orm';
import { randomUUID } from 'node:crypto';
import { and } from 'drizzle-orm';

import { db } from '@/db/client';
import { auditLogs, staffUsers } from '@/db/schema';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';

import { toAuditLogDTO, type AuditLogDTO } from './dto';
import { cursorCondition } from './paging';

export const AUDIT_ACTIONS = [
  'order.assign',
  'order.cancel',
  'order.note',
  'order.payment_link',
  'order.status_change',
  // Jejak halaman /simulasi: perjalanan yang dijalankan staf atas nama penumpang & driver.
  'order.simulate_attach',
  'order.simulate_create',
  'order.simulate_pickup',
  'order.simulate_complete',
  'order.simulate_message',
  // Halaman /simulasi juga bisa mengonlinekan driver dan memindahkan posisinya (armada uji).
  'driver.simulate_state',
  // Notifikasi percobaan dari halaman /simulasi — jejaknya berguna saat menelusuri
  // "apakah server benar-benar mengirim?".
  'driver.push_test',
  'driver.wallet_topup',
  'driver.topup_sync',
  'customer.wallet_topup',
  'customer.topup_sync',
  'driver.verify_document',
  'driver.reject_document',
  'driver.suspend',
  'driver.activate',
  'driver.update_photo',
  'driver.remove_photo',
  'customer.block',
  'customer.unblock',
  'payment.refund',
  'voucher.create',
  'voucher.update',
  'fare.update',
  'settings.update',
  'staff.create',
  'staff.revoke',
  'staff.login',
  'staff.login_failed',
  'permission.denied',
] as const;

export type AuditAction = (typeof AUDIT_ACTIONS)[number];

/** Field yang tidak boleh pernah masuk audit log. */
const REDACTED_FIELDS = new Set([
  'password',
  'passwordhash',
  'password_hash',
  'token',
  'tokenhash',
  'token_hash',
  'authorization',
]);

function redactSnapshot(value: unknown): Record<string, unknown> | null {
  if (value === null || value === undefined) return null;
  if (typeof value !== 'object') return { value: String(value) };

  const output: Record<string, unknown> = {};
  for (const [key, entry] of Object.entries(value as Record<string, unknown>)) {
    output[key] = REDACTED_FIELDS.has(key.toLowerCase()) ? '[redacted]' : entry;
  }

  return output;
}

export interface RecordAuditInput {
  staffUserId: string | null;
  action: AuditAction;
  entityType: string;
  entityId?: string | null;
  before?: unknown;
  after?: unknown;
  ip?: string | null;
}

export async function recordAudit(input: RecordAuditInput): Promise<void> {
  await db.insert(auditLogs).values({
    id: randomUUID(),
    staffUserId: input.staffUserId,
    action: input.action,
    entityType: input.entityType,
    entityId: input.entityId ?? null,
    before: redactSnapshot(input.before),
    after: redactSnapshot(input.after),
    ip: input.ip ?? null,
  });
}

export interface AuditLogFilters {
  cursor?: string | undefined;
  limit?: string | number | undefined;
  action?: string | undefined;
  entityType?: string | undefined;
}

export async function listAuditLogs(
  filters: AuditLogFilters,
): Promise<{ items: AuditLogDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(filters.limit);
  const cursor = filters.cursor ? decodeCursor(filters.cursor) : null;

  const conditions: SQL[] = [];
  const cursorWhere = cursorCondition(auditLogs.createdAt, auditLogs.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);
  if (filters.action) conditions.push(eq(auditLogs.action, filters.action));
  if (filters.entityType) conditions.push(eq(auditLogs.entityType, filters.entityType));

  const rows = await db
    .select({ log: auditLogs, staffName: staffUsers.name })
    .from(auditLogs)
    .leftJoin(staffUsers, eq(staffUsers.id, auditLogs.staffUserId))
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(desc(auditLogs.createdAt), desc(auditLogs.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.log.id, createdAt: row.log.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toAuditLogDTO(entry.row.log, entry.row.staffName)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}
