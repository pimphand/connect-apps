import { and, eq, gte, inArray, lt, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { orders, users } from '@/db/schema';
import { startOfDayInAppZone } from '@/lib/datetime';
import { timeZoneForCoordinates } from '@/lib/timezone';
import type { OrderStatus } from '@/types/orders';

import { averageAssignmentWaitSeconds, countDriversByState } from './driver.service';

export interface DashboardSummary {
  orders_today: number;
  completed_today: number;
  cancelled_today: number;
  gmv_today: number;
  drivers_online: number;
  drivers_pending_review: number;
  average_wait_seconds: number | null;
  waiting_orders: number;
  oldest_waiting_minutes: number | null;
  orders_per_status: { status: OrderStatus; total: number }[];
}

export async function getDashboardSummary(now: Date = new Date()): Promise<DashboardSummary> {
  const dayStart = startOfDayInAppZone(now);
  const dayEnd = new Date(dayStart.getTime() + 24 * 60 * 60 * 1000);

  const [totalsRows, statusRows, driverStates, waitSeconds, waitingRows] = await Promise.all([
    db
      .select({
        total: sql<number>`COUNT(*)::int`,
        completed: sql<number>`COUNT(*) FILTER (WHERE ${orders.status} = 'completed')::int`,
        cancelled: sql<number>`COUNT(*) FILTER (WHERE ${orders.status} = 'cancelled')::int`,
        gmv: sql<number>`COALESCE(SUM(${orders.total}) FILTER (WHERE ${orders.status} = 'completed'), 0)::bigint`,
      })
      .from(orders)
      .where(and(gte(orders.createdAt, dayStart), lt(orders.createdAt, dayEnd))),
    db
      .select({ status: orders.status, total: sql<number>`COUNT(*)::int` })
      .from(orders)
      .where(and(gte(orders.createdAt, dayStart), lt(orders.createdAt, dayEnd)))
      .groupBy(orders.status),
    countDriversByState(),
    averageAssignmentWaitSeconds(dayStart),
    db
      .select({
        total: sql<number>`COUNT(*)::int`,
        oldest: sql<string | null>`MIN(${orders.createdAt})`,
      })
      .from(orders)
      .where(inArray(orders.status, ['pending', 'searching_driver'])),
  ]);

  const totals = totalsRows[0];
  const waiting = waitingRows[0];

  return {
    orders_today: totals?.total ?? 0,
    completed_today: totals?.completed ?? 0,
    cancelled_today: totals?.cancelled ?? 0,
    gmv_today: Number(totals?.gmv ?? 0),
    drivers_online: driverStates.online,
    drivers_pending_review: driverStates.pending_review,
    average_wait_seconds: waitSeconds,
    waiting_orders: waiting?.total ?? 0,
    oldest_waiting_minutes: waiting?.oldest
      ? Math.max(Math.round((now.getTime() - new Date(waiting.oldest).getTime()) / 60000), 0)
      : null,
    orders_per_status: statusRows.map((row) => ({ status: row.status, total: row.total })),
  };
}

export interface RecentOrderRow {
  id: string;
  code: string;
  status: OrderStatus;
  customer_name: string;
  total: number;
  created_at: string;
  /** Zona waktu titik jemput order — dipakai halaman untuk merender waktu lokalnya. */
  timezone: string;
}

/** Lima order terbaru untuk tabel ringkas di halaman ringkasan. */
export async function getRecentOrders(limit = 5): Promise<RecentOrderRow[]> {
  const rows = await db
    .select({
      id: orders.id,
      code: orders.code,
      status: orders.status,
      customerName: users.name,
      total: orders.total,
      pickupLat: orders.pickupLat,
      pickupLng: orders.pickupLng,
      createdAt: orders.createdAt,
    })
    .from(orders)
    .innerJoin(users, eq(users.id, orders.customerId))
    .orderBy(sql`${orders.createdAt} DESC`)
    .limit(Math.min(limit, 20));

  return rows.map((row) => ({
    id: row.id,
    code: row.code,
    status: row.status,
    customer_name: row.customerName,
    total: row.total,
    created_at: row.createdAt.toISOString(),
    timezone: timeZoneForCoordinates(row.pickupLat, row.pickupLng),
  }));
}
