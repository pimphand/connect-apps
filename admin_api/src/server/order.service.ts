import { randomUUID } from 'node:crypto';

import { TZDate } from '@date-fns/tz';
import { and, desc, eq, gte, inArray, lt, or, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import {
  drivers,
  orderEvents,
  orderNotes,
  orderSequences,
  orders,
  staffUsers,
  users,
  voucherRedemptions,
  vouchers,
} from '@/db/schema';
import { APP_TIME_ZONE, parseFromBoundary, parseToBoundary } from '@/lib/datetime';
import { distanceMeters } from '@/lib/geo';
import { businessError, conflict, notFound } from '@/lib/http/errors';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';
import {
  canTransition,
  type ActorType,
  type OrderStatus,
  type PaymentMethodValue,
  type ServiceType,
} from '@/types/orders';

import { recordAudit } from './audit.service';
import {
  toOrderDTO,
  toOrderEventDTO,
  toOrderNoteDTO,
  type OrderDetailDTO,
  type OrderDTO,
  type OrderRefs,
  type OrderRow,
} from './dto';
import { estimateFare } from './fare.service';
import { hashRequest, withIdempotency } from './idempotency.service';
import { assertSufficientBalance, createPaymentForOrder, failOrderPayment, settleOrderPayment } from './payment.service';
import { cursorCondition } from './paging';
import { releaseVoucherUsage, reserveVoucherUsage, validateVoucherForUser } from './voucher.service';

export const ACTIVE_ORDER_STATUSES: readonly OrderStatus[] = [
  'pending',
  'searching_driver',
  'driver_assigned',
  'driver_arriving',
  'driver_arrived',
  'trip_started',
];

export interface CreateOrderInput {
  serviceType: ServiceType;
  pickup: { address: string; lat: number; lng: number };
  drop: { address: string; lat: number; lng: number };
  paymentMethod: PaymentMethodValue;
  voucherCode?: string | undefined;
}

export interface OrderActor {
  type: ActorType;
  id: string | null;
}

export function actorTypeForRole(role: 'admin' | 'ops' | 'finance' | 'support'): ActorType {
  return role === 'admin' ? 'admin' : 'ops';
}

/** Penomoran atomic per tahun: ORD-2026-0001. */
export async function nextOrderCode(now: Date = new Date()): Promise<string> {
  const year = new TZDate(now, APP_TIME_ZONE).getFullYear();

  const [row] = await db
    .insert(orderSequences)
    .values({ year, lastNumber: 1 })
    .onConflictDoUpdate({
      target: orderSequences.year,
      set: { lastNumber: sql`${orderSequences.lastNumber} + 1`, updatedAt: now },
    })
    .returning({ lastNumber: orderSequences.lastNumber });

  return `ORD-${year}-${String(row?.lastNumber ?? 1).padStart(4, '0')}`;
}

export async function getActiveOrderForCustomer(userId: string): Promise<OrderRow | null> {
  const [row] = await db
    .select()
    .from(orders)
    .where(and(eq(orders.customerId, userId), inArray(orders.status, [...ACTIVE_ORDER_STATUSES])))
    .limit(1);

  return row ?? null;
}

/**
 * Order dibuat sekali walau tombol klien ditekan dua kali: Idempotency-Key sama
 * mengembalikan hasil yang tersimpan selama 24 jam.
 */
export async function createOrder(input: {
  userId: string;
  input: CreateOrderInput;
  idempotencyKey: string;
}): Promise<OrderDTO> {
  const result = await withIdempotency<OrderDTO>({
    key: input.idempotencyKey,
    endpoint: 'POST /api/v1/orders',
    actorId: input.userId,
    requestHash: hashRequest(input.input),
    run: async () => ({ data: await placeOrder(input.userId, input.input), status: 201 }),
  });

  return result.data;
}

async function placeOrder(userId: string, input: CreateOrderInput): Promise<OrderDTO> {
  await enforceRateLimit({ bucket: `orders:create:${userId}`, limit: 20, windowSeconds: 60 });

  if (await getActiveOrderForCustomer(userId)) {
    throw conflict('ACTIVE_ORDER_EXISTS', 'Selesaikan atau batalkan order yang sedang berjalan dulu.');
  }

  const distance = distanceMeters(input.pickup, input.drop);
  const baseEstimate = await estimateFare({
    serviceType: input.serviceType,
    distanceMeters: distance,
    discount: 0,
  });

  const voucher = input.voucherCode
    ? await validateVoucherForUser({
        code: input.voucherCode,
        userId,
        fare: baseEstimate.total,
      })
    : null;

  const estimate = voucher
    ? await estimateFare({
        serviceType: input.serviceType,
        distanceMeters: distance,
        discount: voucher.discount,
      })
    : baseEstimate;

  if (input.paymentMethod === 'connectpay') {
    await assertSufficientBalance(userId, estimate.total);
  }

  if (voucher) await reserveVoucherUsage(voucher.voucherId);

  const orderId = randomUUID();
  const code = await nextOrderCode();
  const now = new Date();

  try {
    await db.transaction(async (tx) => {
      await tx.insert(orders).values({
        id: orderId,
        code,
        customerId: userId,
        serviceType: input.serviceType,
        status: 'pending',
        pickupAddress: input.pickup.address,
        pickupLat: input.pickup.lat,
        pickupLng: input.pickup.lng,
        dropAddress: input.drop.address,
        dropLat: input.drop.lat,
        dropLng: input.drop.lng,
        distanceMeters: distance,
        fare: estimate.total + estimate.discount,
        discount: estimate.discount,
        total: estimate.total,
        voucherId: voucher?.voucherId ?? null,
        paymentMethod: input.paymentMethod,
        createdAt: now,
        updatedAt: now,
      });
      await tx.insert(orderEvents).values({
        id: randomUUID(),
        orderId,
        fromStatus: null,
        toStatus: 'pending',
        actorType: 'customer',
        actorId: userId,
        note: 'Order dibuat penumpang',
        createdAt: now,
      });

      if (voucher) {
        await tx.insert(voucherRedemptions).values({
          id: randomUUID(),
          voucherId: voucher.voucherId,
          userId,
          orderId,
          discountedAmount: voucher.discount,
          createdAt: now,
        });
      }
    });
  } catch (error) {
    // Kuota voucher sudah terkunci di langkah sebelumnya; kalau order gagal, kembalikan.
    if (voucher) await releaseVoucherUsage(voucher.voucherId);
    throw error;
  }

  await createPaymentForOrder({ orderId, method: input.paymentMethod, amount: estimate.total });

  return getOrderDetail(orderId);
}

const orderRefsSelection = {
  order: orders,
  customer: { id: users.id, name: users.name, phone: users.phone },
  driver: {
    id: drivers.id,
    name: drivers.name,
    phone: drivers.phone,
    vehicleType: drivers.vehicleType,
    plateNumber: drivers.plateNumber,
    status: drivers.status,
    isOnline: drivers.isOnline,
  },
  voucherCode: vouchers.code,
};

function orderListQuery() {
  return db
    .select(orderRefsSelection)
    .from(orders)
    .innerJoin(users, eq(users.id, orders.customerId))
    .leftJoin(drivers, eq(drivers.id, orders.driverId))
    .leftJoin(vouchers, eq(vouchers.id, orders.voucherId));
}

type OrderJoinRow = Awaited<ReturnType<typeof orderListQuery>>[number];

function toRefs(row: OrderJoinRow): OrderRefs {
  return {
    customer: { id: row.customer.id, name: row.customer.name, phone: row.customer.phone },
    driver: row.driver?.id
      ? {
          id: row.driver.id,
          name: row.driver.name,
          phone: row.driver.phone,
          vehicle_type: row.driver.vehicleType,
          plate_number: row.driver.plateNumber,
          status: row.driver.status,
          is_online: row.driver.isOnline,
        }
      : null,
    voucherCode: row.voucherCode,
  };
}

export interface OrderFilters {
  status?: OrderStatus | undefined;
  serviceType?: string | undefined;
  paymentMethod?: string | undefined;
  customerId?: string | undefined;
  driverId?: string | undefined;
  from?: string | undefined;
  to?: string | undefined;
  cursor?: string | undefined;
  limit?: string | number | undefined;
  /** Batasi ke satu penumpang (dipakai endpoint mobile). */
  scopeCustomerId?: string | undefined;
  /** Batasi ke satu driver (dipakai endpoint driver). */
  scopeDriverId?: string | undefined;
}

function buildOrderConditions(filters: OrderFilters, cursor: ReturnType<typeof decodeCursor> | null): SQL[] {
  const conditions: SQL[] = [];

  const cursorWhere = cursorCondition(orders.createdAt, orders.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);
  if (filters.status) conditions.push(eq(orders.status, filters.status));
  if (filters.serviceType) conditions.push(eq(orders.serviceType, filters.serviceType));
  if (filters.paymentMethod) conditions.push(eq(orders.paymentMethod, filters.paymentMethod as PaymentMethodValue));
  if (filters.customerId) conditions.push(eq(orders.customerId, filters.customerId));
  if (filters.driverId) conditions.push(eq(orders.driverId, filters.driverId));
  if (filters.scopeCustomerId) conditions.push(eq(orders.customerId, filters.scopeCustomerId));
  if (filters.scopeDriverId) conditions.push(eq(orders.driverId, filters.scopeDriverId));
  if (filters.from) conditions.push(gte(orders.createdAt, parseFromBoundary(filters.from)));
  if (filters.to) conditions.push(lt(orders.createdAt, parseToBoundary(filters.to)));

  return conditions;
}

export async function listOrders(
  filters: OrderFilters,
): Promise<{ items: OrderDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(filters.limit);
  const cursor = filters.cursor ? decodeCursor(filters.cursor) : null;
  const conditions = buildOrderConditions(filters, cursor);

  const rows = await orderListQuery()
    .where(conditions.length > 0 ? and(...conditions) : undefined)
    .orderBy(desc(orders.createdAt), desc(orders.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.order.id, createdAt: row.order.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toOrderDTO(entry.row.order, toRefs(entry.row))),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

/** Satu query join untuk detail + daftar; tidak ada query di dalam loop. */
async function loadOrderJoin(orderId: string): Promise<OrderJoinRow | null> {
  const [row] = await orderListQuery().where(eq(orders.id, orderId)).limit(1);
  return row ?? null;
}

export async function getOrderDetail(orderId: string): Promise<OrderDetailDTO> {
  const joined = await loadOrderJoin(orderId);
  if (!joined) throw notFound('Order tidak ditemukan.');

  const [events, notes] = await Promise.all([loadTimeline(orderId), loadNotes(orderId)]);

  return {
    ...toOrderDTO(joined.order, toRefs(joined)),
    timeline: events,
    notes,
  };
}

export async function getCustomerOrderDetail(userId: string, orderId: string): Promise<OrderDetailDTO> {
  const joined = await loadOrderJoin(orderId);

  // 404 juga dipakai saat order milik orang lain supaya keberadaannya tidak bocor.
  if (!joined || joined.order.customerId !== userId) {
    throw notFound('Order tidak ditemukan.');
  }

  const [events, notes] = await Promise.all([loadTimeline(orderId), loadNotes(orderId)]);

  return { ...toOrderDTO(joined.order, toRefs(joined)), timeline: events, notes };
}

async function loadTimeline(orderId: string) {
  const events = await db
    .select()
    .from(orderEvents)
    .where(eq(orderEvents.orderId, orderId))
    .orderBy(orderEvents.createdAt, orderEvents.id);

  const actorNames = await loadActorNames(events);

  return events.map((event) => toOrderEventDTO(event, event.actorId ? (actorNames.get(event.actorId) ?? null) : null));
}

async function loadActorNames(events: { actorType: ActorType; actorId: string | null }[]) {
  const customerIds = new Set<string>();
  const driverIds = new Set<string>();
  const staffIds = new Set<string>();

  for (const event of events) {
    if (!event.actorId) continue;
    if (event.actorType === 'customer') customerIds.add(event.actorId);
    else if (event.actorType === 'driver') driverIds.add(event.actorId);
    else if (event.actorType === 'ops' || event.actorType === 'admin') staffIds.add(event.actorId);
  }

  const names = new Map<string, string>();
  if (customerIds.size > 0) {
    const rows = await db
      .select({ id: users.id, name: users.name })
      .from(users)
      .where(inArray(users.id, [...customerIds]));
    for (const row of rows) names.set(row.id, row.name);
  }
  if (driverIds.size > 0) {
    const rows = await db
      .select({ id: drivers.id, name: drivers.name })
      .from(drivers)
      .where(inArray(drivers.id, [...driverIds]));
    for (const row of rows) names.set(row.id, row.name);
  }
  if (staffIds.size > 0) {
    const rows = await db
      .select({ id: staffUsers.id, name: staffUsers.name })
      .from(staffUsers)
      .where(inArray(staffUsers.id, [...staffIds]));
    for (const row of rows) names.set(row.id, row.name);
  }

  return names;
}

async function loadNotes(orderId: string) {
  const rows = await db
    .select({ note: orderNotes, staffName: staffUsers.name })
    .from(orderNotes)
    .innerJoin(staffUsers, eq(staffUsers.id, orderNotes.staffUserId))
    .where(eq(orderNotes.orderId, orderId))
    .orderBy(desc(orderNotes.createdAt))
    .limit(50);

  return rows.map((row) => toOrderNoteDTO(row.note, row.staffName));
}

export interface TransitionOptions {
  note?: string | undefined;
  cancelReason?: string | undefined;
}

/**
 * Satu-satunya jalur perubahan status order: validasi transisi, update bersyarat
 * status lama (anti-race), catat order_events, lalu efek samping pembayaran.
 */
export async function transitionOrder(
  orderId: string,
  to: OrderStatus,
  actor: OrderActor,
  options: TransitionOptions = {},
): Promise<OrderRow> {
  const [current] = await db.select().from(orders).where(eq(orders.id, orderId)).limit(1);
  if (!current) throw notFound('Order tidak ditemukan.');

  if (!canTransition(current.status, to)) {
    throw conflict(
      'ORDER_INVALID_STATUS',
      `Order berstatus ${current.status} tidak bisa diubah ke ${to}.`,
      { from: current.status, to },
    );
  }

  const now = new Date();
  const updated = await db
    .update(orders)
    .set({
      status: to,
      updatedAt: now,
      ...(to === 'cancelled'
        ? { cancelReason: options.cancelReason ?? null, cancelledBy: actor.type, cancelledAt: now }
        : {}),
    })
    .where(and(eq(orders.id, orderId), eq(orders.status, current.status)))
    .returning();

  const row = updated[0];
  if (!row) {
    throw conflict('ORDER_STATUS_CHANGED', 'Status order berubah oleh proses lain. Muat ulang data order.');
  }

  await db.insert(orderEvents).values({
    id: randomUUID(),
    orderId,
    fromStatus: current.status,
    toStatus: to,
    actorType: actor.type,
    actorId: actor.id,
    note: options.note ?? null,
    createdAt: now,
  });

  if (to === 'completed') await settleOrderPayment(orderId);
  if (to === 'cancelled') await failOrderPayment(orderId);

  return row;
}

export async function cancelOrderByCustomer(input: {
  userId: string;
  orderId: string;
  reason: string;
}): Promise<OrderDetailDTO> {
  const detail = await getCustomerOrderDetail(input.userId, input.orderId);

  if (!detail.can_cancel) {
    throw conflict('ORDER_INVALID_STATUS', 'Order pada tahap ini tidak bisa dibatalkan sendiri.');
  }

  await transitionOrder(input.orderId, 'cancelled', { type: 'customer', id: input.userId }, {
    cancelReason: input.reason,
    note: `Dibatalkan penumpang: ${input.reason}`,
  });

  return getCustomerOrderDetail(input.userId, input.orderId);
}

const ASSIGNABLE_STATUSES: readonly OrderStatus[] = ['pending', 'searching_driver', 'driver_assigned'];

export async function assignDriverToOrder(input: {
  staff: { id: string; role: 'admin' | 'ops' | 'finance' | 'support' };
  orderId: string;
  driverId: string;
  ip: string | null;
}): Promise<OrderDetailDTO> {
  const [order] = await db.select().from(orders).where(eq(orders.id, input.orderId)).limit(1);
  if (!order) throw notFound('Order tidak ditemukan.');

  if (!ASSIGNABLE_STATUSES.includes(order.status)) {
    throw conflict('ORDER_INVALID_STATUS', 'Order yang sedang berjalan tidak bisa diganti drivernya.');
  }

  const [driver] = await db.select().from(drivers).where(eq(drivers.id, input.driverId)).limit(1);
  if (!driver || driver.deletedAt) throw notFound('Driver tidak ditemukan.');
  if (driver.status !== 'active') {
    throw businessError('DRIVER_NOT_ACTIVE', 'Driver ini belum aktif atau sedang disuspend.');
  }

  const now = new Date();
  const updated = await db
    .update(orders)
    .set({ driverId: driver.id, status: 'driver_assigned', updatedAt: now })
    .where(and(eq(orders.id, order.id), eq(orders.status, order.status)))
    .returning({ id: orders.id });

  if (updated.length === 0) {
    throw conflict('ORDER_STATUS_CHANGED', 'Status order berubah oleh proses lain. Muat ulang data order.');
  }

  await db.insert(orderEvents).values({
    id: randomUUID(),
    orderId: order.id,
    fromStatus: order.status,
    toStatus: 'driver_assigned',
    actorType: actorTypeForRole(input.staff.role),
    actorId: input.staff.id,
    note: `Driver ${driver.name} ditugaskan`,
    createdAt: now,
  });

  await recordAudit({
    staffUserId: input.staff.id,
    action: 'order.assign',
    entityType: 'order',
    entityId: order.id,
    before: { driver_id: order.driverId, status: order.status },
    after: { driver_id: driver.id, status: 'driver_assigned' },
    ip: input.ip,
  });

  return getOrderDetail(order.id);
}

export async function cancelOrderByStaff(input: {
  staff: { id: string; role: 'admin' | 'ops' | 'finance' | 'support' };
  orderId: string;
  reason: string;
  ip: string | null;
}): Promise<OrderDetailDTO> {
  const [order] = await db.select().from(orders).where(eq(orders.id, input.orderId)).limit(1);
  if (!order) throw notFound('Order tidak ditemukan.');

  await transitionOrder(order.id, 'cancelled', { type: actorTypeForRole(input.staff.role), id: input.staff.id }, {
    cancelReason: input.reason,
    note: `Dibatalkan tim ops: ${input.reason}`,
  });

  await recordAudit({
    staffUserId: input.staff.id,
    action: 'order.cancel',
    entityType: 'order',
    entityId: order.id,
    before: { status: order.status },
    after: { status: 'cancelled', cancel_reason: input.reason },
    ip: input.ip,
  });

  return getOrderDetail(order.id);
}

export async function addOrderNote(input: {
  staff: { id: string };
  orderId: string;
  body: string;
  ip: string | null;
}): Promise<OrderDetailDTO> {
  const [order] = await db.select({ id: orders.id }).from(orders).where(eq(orders.id, input.orderId)).limit(1);
  if (!order) throw notFound('Order tidak ditemukan.');

  await db.insert(orderNotes).values({
    id: randomUUID(),
    orderId: order.id,
    staffUserId: input.staff.id,
    body: input.body,
  });

  await recordAudit({
    staffUserId: input.staff.id,
    action: 'order.note',
    entityType: 'order',
    entityId: order.id,
    after: { body: input.body },
    ip: input.ip,
  });

  return getOrderDetail(order.id);
}

export interface DashboardSummary {
  orders_today: number;
  gmv_today: number;
  cancelled_today: number;
  failed_today: number;
  drivers_online: number;
  drivers_pending_review: number;
  average_wait_seconds: number | null;
  orders_in_pool: number;
  orders_per_status: { status: OrderStatus; total: number }[];
}

export async function getOrderCodesForIds(ids: string[]): Promise<Map<string, string>> {
  if (ids.length === 0) return new Map();

  const rows = await db
    .select({ id: orders.id, code: orders.code })
    .from(orders)
    .where(inArray(orders.id, ids));

  return new Map(rows.map((row) => [row.id, row.code]));
}

export async function findOrdersOwnedByDriver(driverId: string, statuses: OrderStatus[]): Promise<OrderRow[]> {
  return db
    .select()
    .from(orders)
    .where(and(eq(orders.driverId, driverId), inArray(orders.status, statuses)))
    .orderBy(desc(orders.createdAt))
    .limit(20);
}

export async function driverCanActOnOrder(orderId: string, driverId: string): Promise<OrderRow> {
  const [order] = await db.select().from(orders).where(eq(orders.id, orderId)).limit(1);

  if (!order || order.driverId !== driverId) {
    throw notFound('Order tidak ditemukan.');
  }

  return order;
}

/** Driver menerima order: driver langsung ditetapkan dan status naik ke driver_assigned. */
export async function driverAcceptOrder(input: {
  driverId: string;
  orderId: string;
}): Promise<OrderDetailDTO> {
  const [driver] = await db.select().from(drivers).where(eq(drivers.id, input.driverId)).limit(1);
  if (!driver || driver.status !== 'active') {
    throw businessError('DRIVER_NOT_ACTIVE', 'Akun driver belum aktif sehingga belum bisa menerima order.');
  }

  const [order] = await db.select().from(orders).where(eq(orders.id, input.orderId)).limit(1);
  if (!order) throw notFound('Order tidak ditemukan.');
  if (order.driverId && order.driverId !== driver.id) {
    throw conflict('ORDER_TAKEN', 'Order ini sudah diambil driver lain.');
  }

  const now = new Date();
  const updated = await db
    .update(orders)
    .set({ driverId: driver.id, status: 'driver_assigned', updatedAt: now })
    .where(
      and(
        eq(orders.id, order.id),
        eq(orders.status, order.status),
        inArray(orders.status, ['pending', 'searching_driver', 'driver_assigned']),
      ),
    )
    .returning({ id: orders.id });

  if (updated.length === 0) {
    throw conflict('ORDER_INVALID_STATUS', 'Order ini sudah tidak bisa diambil lagi.');
  }

  await db.insert(orderEvents).values({
    id: randomUUID(),
    orderId: order.id,
    fromStatus: order.status,
    toStatus: 'driver_assigned',
    actorType: 'driver',
    actorId: driver.id,
    note: `Diterima driver ${driver.name}`,
    createdAt: now,
  });

  return getOrderDetail(order.id);
}

export async function listAvailableOrdersForDrivers(limit = 20): Promise<OrderDTO[]> {
  const rows = await orderListQuery()
    .where(or(eq(orders.status, 'pending'), eq(orders.status, 'searching_driver')))
    .orderBy(orders.createdAt)
    .limit(Math.min(limit, 50));

  return rows.map((row) => toOrderDTO(row.order, toRefs(row)));
}
