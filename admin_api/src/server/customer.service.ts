import { and, desc, eq, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import { orders, users, wallets } from '@/db/schema';
import { conflict, notFound } from '@/lib/http/errors';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';

import { recordAudit } from './audit.service';
import { toCustomerDTO, type CustomerDTO, type CustomerDetailDTO, type CustomerRow } from './dto';
import { cursorCondition } from './paging';

export interface CustomerFilters {
  cursor?: string | undefined;
  limit?: string | number | undefined;
  status?: CustomerRow['status'] | undefined;
  search?: string | undefined;
}

export async function listCustomers(
  filters: CustomerFilters,
): Promise<{ items: CustomerDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(filters.limit);
  const cursor = filters.cursor ? decodeCursor(filters.cursor) : null;

  const conditions: SQL[] = [sql`${users.deletedAt} IS NULL`];
  const cursorWhere = cursorCondition(users.createdAt, users.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);
  if (filters.status) conditions.push(eq(users.status, filters.status));
  if (filters.search) {
    const term = `%${filters.search}%`;
    conditions.push(sql`(${users.name} ILIKE ${term} OR ${users.email} ILIKE ${term} OR ${users.phone} ILIKE ${term})`);
  }

  const rows = await db
    .select({ user: users, balance: wallets.balance })
    .from(users)
    .leftJoin(wallets, eq(wallets.userId, users.id))
    .where(and(...conditions))
    .orderBy(desc(users.createdAt), desc(users.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.user.id, createdAt: row.user.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toCustomerDTO(entry.row.user, entry.row.balance ?? 0)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

export async function getCustomerById(userId: string): Promise<CustomerRow> {
  const [row] = await db.select().from(users).where(eq(users.id, userId)).limit(1);
  if (!row || row.deletedAt) throw notFound('Penumpang tidak ditemukan.');

  return row;
}

export async function getCustomerDetail(userId: string): Promise<CustomerDetailDTO> {
  const customer = await getCustomerById(userId);

  // Satu query agregat, bukan query per order.
  const [stats] = await db
    .select({
      total: sql<number>`COUNT(*)::int`,
      completed: sql<number>`COUNT(*) FILTER (WHERE ${orders.status} = 'completed')::int`,
      cancelled: sql<number>`COUNT(*) FILTER (WHERE ${orders.status} = 'cancelled')::int`,
      spend: sql<number>`COALESCE(SUM(${orders.total}) FILTER (WHERE ${orders.status} = 'completed'), 0)::bigint`,
    })
    .from(orders)
    .where(eq(orders.customerId, userId));

  const [wallet] = await db
    .select({ balance: wallets.balance })
    .from(wallets)
    .where(eq(wallets.userId, userId))
    .limit(1);

  return {
    ...toCustomerDTO(customer, wallet?.balance ?? 0),
    total_orders: stats?.total ?? 0,
    completed_orders: stats?.completed ?? 0,
    cancelled_orders: stats?.cancelled ?? 0,
    total_spend: Number(stats?.spend ?? 0),
  };
}

export async function setCustomerBlocked(input: {
  staff: { id: string };
  userId: string;
  blocked: boolean;
  reason?: string | undefined;
  ip: string | null;
}): Promise<CustomerDetailDTO> {
  const customer = await getCustomerById(input.userId);

  if (input.blocked && customer.status === 'blocked') {
    throw conflict('CUSTOMER_ALREADY_BLOCKED', 'Akun ini sudah diblokir.');
  }
  if (!input.blocked && customer.status === 'active') {
    throw conflict('CUSTOMER_NOT_BLOCKED', 'Akun ini tidak sedang diblokir.');
  }

  await db
    .update(users)
    .set({ status: input.blocked ? 'blocked' : 'active', updatedAt: new Date() })
    .where(eq(users.id, customer.id));

  await recordAudit({
    staffUserId: input.staff.id,
    action: input.blocked ? 'customer.block' : 'customer.unblock',
    entityType: 'user',
    entityId: customer.id,
    before: { status: customer.status },
    after: { status: input.blocked ? 'blocked' : 'active', reason: input.reason ?? null },
    ip: input.ip,
  });

  return getCustomerDetail(customer.id);
}
