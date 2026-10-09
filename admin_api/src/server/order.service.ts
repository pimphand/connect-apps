import { randomUUID } from 'node:crypto';

import { TZDate } from '@date-fns/tz';
import { and, asc, desc, eq, gt, gte, inArray, isNull, lt, notExists, or, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import type { Principal } from '@/lib/auth/jwt';
import {
  drivers,
  orderEvents,
  orderNotes,
  orderOffers,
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
import { checkOfferRadius, isWithinOfferRadius } from '@/lib/offer-radius';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';
import {
  CANCELLABLE_STATUSES,
  SERVICE_TYPES,
  canTransition,
  canVehicleServeService,
  isAvailableOrder,
  serviceTypesForVehicle,
  type ActorType,
  type OrderStatus,
  type PaymentMethodValue,
  type ServiceType,
} from '@/types/orders';

import { recordAudit } from './audit.service';
import { sendDriverGreetingMessage } from './driver-greeting.service';
import { forceOfflineWhenBalanceBelowMinimum } from './driver.service';
import { chargeDriverPlatformFeeForCashOrder } from './driver-wallet.service';
import {
  toOrderDTO,
  toOrderEventDTO,
  toOrderNoteDTO,
  type DriverOfferDTO,
  type DriverRatingSummaryDTO,
  type OrderDetailDTO,
  type OrderDTO,
  type OrderRatingDTO,
  type OrderRefs,
  type OrderRow,
} from './dto';
import { estimateFare } from './fare.service';
import { hashRequest, withIdempotency } from './idempotency.service';
import { recordOfferAcceptedBestEffort, recordOfferDeclinedOrExcluded } from './offer.service';
import { assertSufficientBalance, createPaymentForOrder, failOrderPayment, settleOrderPayment } from './payment.service';
import { cursorCondition } from './paging';
import { clearOrderOfferDeadline, publishOrderEvent } from '@/realtime/publish';
import {
  publishOrderOfferAvailable,
  publishOrderOfferRemoved,
  publishOrderOfferRemovedForDriver,
  publishRequestAvailable,
  publishRequestRemoved,
} from './request-feed.service';
import {
  getDriverRatingSummaries,
  getDriverRatingSummary,
  getOrderRating,
  getRatingsForOrderIds,
} from './rating.service';
import { warmOrderRoute } from './route.service';
import { getOfferRadiusMeters } from './settings.service';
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

/**
 * Penomoran atomic per tahun: ORD-2026-0001.
 *
 * Nomor baru selalu melompati kode yang sudah ada di tabel `orders` (mis. hasil
 * `db:seed` atau impor yang menulis kode langsung tanpa menyentuh sequence).
 * Tanpa lompatan itu, sequence yang tertinggal dari data membuat order baru
 * bertabrakan dengan indeks unik `orders_code_idx` dan gagal dengan 500.
 * Query `MAX(...)` ini memindai baris tahun berjalan — skala order v1 kecil,
 * jadi jauh lebih murah daripada risiko kode ganda.
 */
export async function nextOrderCode(now: Date = new Date()): Promise<string> {
  const year = new TZDate(now, APP_TIME_ZONE).getFullYear();
  const prefix = `ORD-${year}-`;
  const numberOffset = prefix.length + 1;

  const [existing] = await db
    .select({
      maxNumber: sql<number | null>`MAX(CAST(SUBSTRING(${orders.code}, ${numberOffset}) AS INTEGER))`,
    })
    .from(orders)
    .where(
      sql`${orders.code} LIKE ${`${prefix}%`} AND SUBSTRING(${orders.code}, ${numberOffset}) ~ '^[0-9]+$'`,
    );

  const baseline = Math.max((existing?.maxNumber ?? 0) + 1, 1);

  const [row] = await db
    .insert(orderSequences)
    .values({ year, lastNumber: baseline })
    .onConflictDoUpdate({
      target: orderSequences.year,
      set: {
        lastNumber: sql`GREATEST(${orderSequences.lastNumber} + 1, ${baseline})`,
        updatedAt: now,
      },
    })
    .returning({ lastNumber: orderSequences.lastNumber });

  return `${prefix}${String(row?.lastNumber ?? baseline).padStart(4, '0')}`;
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
    run: async () => ({ data: await placeOrderForCustomer(input.userId, input.input), status: 201 }),
  });

  return result.data;
}

/**
 * Membuat order atas nama satu penumpang.
 *
 * Dipakai dua jalur: klien penumpang (`rateLimit: true`, dibatasi supaya tombol tidak
 * bisa dipakai untuk membanjiri server) dan halaman simulasi staf (`rateLimit: false` —
 * pembatasnya adalah izin `simulation:run`, bukan kuota penumpang). Semua aturan lain
 * tetap sama di kedua jalur: tarif dihitung server, voucher divalidasi, satu order aktif
 * per penumpang, dan baris `payments` selalu dibuat.
 */
export async function placeOrderForCustomer(
  userId: string,
  input: CreateOrderInput,
  options: { rateLimit?: boolean } = {},
): Promise<OrderDTO> {
  if (options.rateLimit ?? true) {
    await enforceRateLimit({ bucket: `orders:create:${userId}`, limit: 20, windowSeconds: 60 });
  }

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

  // Permintaan baru langsung terlihat tanpa ada yang perlu memanggil daftar berkala:
  // staf di halaman simulasi (feed `staff:requests`) dan driver di sekitar titik jemput
  // (feed tawaran masing-masing driver).
  await publishRequestAvailable(orderId);
  await publishOrderOfferAvailable(orderId);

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

function toRefs(
  row: OrderJoinRow,
  extras: { rating?: OrderRatingDTO | null; driverRating?: DriverRatingSummaryDTO } = {},
): OrderRefs {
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
          rating: extras.driverRating?.rating ?? null,
          rating_count: extras.driverRating?.rating_count ?? 0,
        }
      : null,
    voucherCode: row.voucherCode,
    rating: extras.rating ?? null,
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

  // Ringkasan penilaian diambil sekaligus untuk seluruh halaman (bukan satu query per baris).
  const [ratings, driverRatings] = await Promise.all([
    getRatingsForOrderIds(page.items.map((entry) => entry.row.order.id)),
    getDriverRatingSummaries(
      page.items
        .map((entry) => entry.row.driver?.id)
        .filter((id): id is string => Boolean(id)),
    ),
  ]);

  return {
    items: page.items.map((entry) => {
      const driverId = entry.row.driver?.id;
      return toOrderDTO(
        entry.row.order,
        toRefs(entry.row, {
          rating: ratings.get(entry.row.order.id) ?? null,
          driverRating: driverId ? driverRatings.get(driverId) : undefined,
        }),
      );
    }),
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
  const rating = await getOrderRating(orderId);
  const driverRating = joined.order.driverId
    ? await getDriverRatingSummary(joined.order.driverId)
    : undefined;

  return {
    ...toOrderDTO(joined.order, toRefs(joined, { rating, driverRating })),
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
  const rating = await getOrderRating(orderId);
  const driverRating = joined.order.driverId
    ? await getDriverRatingSummary(joined.order.driverId)
    : undefined;

  return {
    ...toOrderDTO(joined.order, toRefs(joined, { rating, driverRating })),
    timeline: events,
    notes,
  };
}

/**
 * Data ringkas untuk **snapshot** pelacakan (`GET /orders/{id}/track`): baris order mentah
 * (butuh kolom rute) + driver. Satu query join, tanpa timeline/notes seperti
 * `getCustomerOrderDetail` supaya tiap sambungan kanal tetap murah.
 */
export async function getTrackedOrderForCustomer(
  userId: string,
  orderId: string,
): Promise<{ order: OrderRow; driver: OrderDetailDTO['driver'] }> {
  const joined = await loadOrderJoin(orderId);

  if (!joined || joined.order.customerId !== userId) {
    throw notFound('Order tidak ditemukan.');
  }

  const driverRating = joined.order.driverId
    ? await getDriverRatingSummary(joined.order.driverId)
    : undefined;

  return { order: joined.order, driver: toRefs(joined, { driverRating }).driver };
}

/**
 * Order yang boleh dilihat rutenya oleh pemanggil:
 * - penumpang: hanya order miliknya;
 * - driver: order yang sudah ditugaskan padanya, atau order yang masih terbuka (belum punya
 *   driver) **dan sesuai jenis kendaraannya** supaya rute penumpang bisa dipratinjau sebelum
 *   ACC. Order di luar itu balas 404 supaya keberadaannya tidak bocor.
 */
export type ChannelViewer = { role: 'customer' | 'driver' | 'staff'; subjectId: string };

/**
 * Apakah pemanggil berhak menyimak kanal realtime order ini?
 *
 * Sengaja lebih ketat dari akses rute (§`orderForRouteViewer`): driver hanya boleh
 * menyimak order yang **sudah** ditugaskan padanya, karena kanal pratinjau sebelum
 * ACC tidak diperlukan (pratinjau rute cukup satu panggilan HTTP).
 *
 * Staf boleh menyimak order mana pun (dashboard memang menampilkan semua order);
 * otorisasinya sendiri dijaga di endpoint tiket lewat izin `order:read`, bukan di sini.
 */
export async function orderChannelAccess(orderId: string, viewer: ChannelViewer): Promise<boolean> {
  const [order] = await db
    .select({ customerId: orders.customerId, driverId: orders.driverId })
    .from(orders)
    .where(eq(orders.id, orderId))
    .limit(1);

  return order ? orderAllowsChannelViewer(order, viewer) : false;
}

/**
 * Aturan kepemilikan satu order, terpisah dari query-nya.
 *
 * Dipisah supaya pemanggil yang **sudah** memegang baris order (mis. chat, yang butuh
 * `status` dan `driver_id` sekaligus) tidak perlu menjalankan aturan akses versi kedua —
 * dulu salinannya ada di beberapa tempat, dan salinan yang tertinggal adalah cara paling
 * mudah membocorkan order orang lain.
 */
export function orderAllowsChannelViewer(
  order: { customerId: string; driverId: string | null },
  viewer: ChannelViewer,
): boolean {
  if (viewer.role === 'staff') return true;

  if (viewer.role === 'customer') return order.customerId === viewer.subjectId;

  return order.driverId !== null && order.driverId === viewer.subjectId;
}

export async function orderForRouteViewer(input: {
  orderId: string;
  viewer: Principal;
}): Promise<OrderRow> {
  const [order] = await db.select().from(orders).where(eq(orders.id, input.orderId)).limit(1);
  if (!order) throw notFound('Order tidak ditemukan.');

  if (input.viewer.kind === 'customer') {
    if (order.customerId !== input.viewer.customer.id) throw notFound('Order tidak ditemukan.');
    return order;
  }

  if (order.driverId === input.viewer.driverId) return order;

  // Kendaraan driver dibaca dari barisnya: hanya order yang cocok yang boleh dipratinjau —
  // order mobil tidak muncul ke driver motor walau id-nya diketahui.
  const [driver] = await db
    .select({ vehicleType: drivers.vehicleType })
    .from(drivers)
    .where(eq(drivers.id, input.viewer.driverId))
    .limit(1);

  const stillOfferable =
    order.driverId === null &&
    driver !== undefined &&
    canVehicleServeService(driver.vehicleType, order.serviceType) &&
    (order.status === 'pending' || order.status === 'searching_driver');

  if (!stillOfferable) throw notFound('Order tidak ditemukan.');

  return order;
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
  /**
   * Status asal yang boleh berubah lewat panggilan ini. Kosong = seluruh transisi yang sah.
   *
   * Dipakai jalur yang aturannya lebih sempit daripada state machine umum — pembatalan oleh
   * penumpang, misalnya: `trip_started → cancelled` sah untuk staf tetapi **tidak** untuk
   * penumpang (`CANCELLABLE_STATUSES`). Tanpa batas ini, pembatalan yang sudah lolos
   * pemeriksaan `can_cancel` lalu kalah balapan dengan konfirmasi penjemputan tetap menulis
   * `cancelled`: statusnya dibaca ulang di sini, dan transisinya sendiri memang sah. Dengan
   * batas ini, update-nya ikut gagal (`409 ORDER_STATUS_CHANGED`) — aturan penumpang jadi
   * berlaku atomik, bukan hanya di pemeriksaan awal.
   */
  allowFrom?: readonly OrderStatus[] | undefined;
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
    .where(
      and(
        eq(orders.id, orderId),
        eq(orders.status, current.status),
        options.allowFrom ? inArray(orders.status, options.allowFrom) : undefined,
      ),
    )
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

  // Satu-satunya jalur perubahan status juga menjadi satu-satunya titik siaran ke kanal
  // order: klien yang tersambung tahu status barunya seketika, tanpa memanggil ulang.
  await publishOrderEvent({ type: 'order.status', order_id: orderId, status: to, at: now.toISOString() });

  // Sekaligus hilangkan dari daftar permintaan/tawaran kalau order sudah tidak bisa diambil
  // lagi (mis. dibatalkan): kartu yang sudah mati tidak boleh tetap bisa diklik.
  if (isAvailableOrder(current.status, current.driverId) && !isAvailableOrder(to, row.driverId)) {
    await publishRequestRemoved(orderId, to === 'cancelled' ? 'cancelled' : 'assigned');
    await publishOrderOfferRemoved(orderId);
    // Order tidak lagi bisa diambil: batalkan alarm gelombang tawarannya.
    await clearOrderOfferDeadline(orderId);
  }

  if (to === 'completed') {
    await settleOrderPayment(orderId);

    // Penyelesaian perjalanan bisa memotong saldo driver (biaya layanan order tunai). Kalau
    // sisanya di bawah batas, driver dikembalikan Offline **setelah** transisinya sah — bukan
    // sebelum, supaya order yang sedang ditutup tidak ikut gagal karena saldonya.
    if (row.driverId) await forceOfflineWhenBalanceBelowMinimum(row.driverId);
  }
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
    // Batas aturan penumpang ikut ke update-nya: kalau driver menyelesaikan penjemputan
    // tepat di sela pemeriksaan di atas, pembatalan gagal — bukan ikut menulis `cancelled`.
    allowFrom: CANCELLABLE_STATUSES,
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

  // Staf tidak boleh menugaskan kendaraan yang tidak melayani layanan order ini: order mobil
  // dengan driver motor akan macet tanpa mungkin diselesaikan.
  if (!canVehicleServeService(driver.vehicleType, order.serviceType)) {
    throw businessError(
      'ORDER_VEHICLE_MISMATCH',
      'Jenis kendaraan driver tidak sesuai dengan layanan order ini.',
      { vehicle_type: driver.vehicleType, service_type: order.serviceType },
    );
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

  await publishOrderEvent({
    type: 'order.status',
    order_id: order.id,
    status: 'driver_assigned',
    at: now.toISOString(),
  });

  // Order ini sudah punya driver: keluarkan dari feed permintaan staf dan tawaran driver.
  await publishRequestRemoved(order.id, 'assigned');
  await publishOrderOfferRemoved(order.id);
  await clearOrderOfferDeadline(order.id);

  // Driver berganti → penumpang menerima sapaan dari driver barunya. Kalau yang ditugaskan
  // orang yang sama (menugaskan ulang order yang sudah dipegangnya), pesannya tidak diulang.
  if (order.driverId !== driver.id) {
    await sendDriverGreetingMessage({ orderId: order.id, driverId: driver.id });
  }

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

  // Pertahanan berlapis: penawaran sudah disaring per kendaraan, tapi driver yang tahu id order
  // tetap tidak boleh mengambil order yang tidak dilayani kendaraannya.
  if (!canVehicleServeService(driver.vehicleType, order.serviceType)) {
    throw businessError(
      'ORDER_VEHICLE_MISMATCH',
      'Order ini tidak sesuai dengan jenis kendaraan Anda.',
      { vehicle_type: driver.vehicleType, service_type: order.serviceType },
    );
  }

  const now = new Date();

  // Batas radius diambil dari pengaturan dashboard (dengan fallback ke konstanta) supaya
  // penegakan di sini dan penawaran di feed memakai angka yang sama.
  const radiusMeters = await getOfferRadiusMeters();

  // Batas radius ditegakkan di sisi **penerimaan**, bukan hanya sisi penawaran. Tanpa ini,
  // driver yang tahu id order bisa mengambilnya dari jarak berapa pun.
  const radius = checkOfferRadius({
    position: { lat: driver.lastLat, lng: driver.lastLng, lastSeenAt: driver.lastSeenAt },
    pickup: { lat: order.pickupLat, lng: order.pickupLng },
    now,
    radiusMeters,
  });

  if (!radius.ok) {
    if (radius.reason === 'position_unknown') {
      throw businessError(
        'DRIVER_POSITION_UNKNOWN',
        'Posisi Anda belum diketahui. Aktifkan lokasi lalu coba lagi.',
      );
    }

    if (radius.reason === 'position_stale') {
      throw businessError(
        'DRIVER_POSITION_STALE',
        'Posisi Anda sudah lama tidak diperbarui. Tunggu aplikasi mengirim lokasi terbaru.',
        { last_seen_at: driver.lastSeenAt?.toISOString() ?? null },
      );
    }

    throw businessError('ORDER_OUT_OF_RANGE', 'Order ini di luar jangkauan radius Anda.', {
      distance_meters: radius.distanceMeters,
      max_distance_meters: radiusMeters,
    });
  }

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

  // Penumpang yang sedang memantau order langsung tahu driver sudah mengambilnya.
  await publishOrderEvent({
    type: 'order.status',
    order_id: order.id,
    status: 'driver_assigned',
    at: now.toISOString(),
  });

  // Order ini sudah punya driver: keluarkan dari feed permintaan staf dan tawaran driver
  // (termasuk feed driver yang bersangkutan, yang tidak perlu lagi melihat tawarannya).
  await publishRequestRemoved(order.id, 'assigned');
  await publishOrderOfferRemoved(order.id);

  // Catat penerimaan untuk skor perilaku dan riwayat tawaran. Best-effort: pencatatan skor
  // tidak boleh menggagalkan ACC yang sudah sah.
  await recordOfferAcceptedBestEffort({ orderId: order.id, driverId: driver.id });
  // Order sudah punya driver: alarm gelombang tawaran tidak perlu berbunyi lagi.
  await clearOrderOfferDeadline(order.id);

  // Driver baru langsung menyapa: penumpang yang sedang menunggu tidak perlu menebak
  // apakah ordernya benar-benar diambil. (Kalau ordernya sudah dipegang driver ini,
  // tidak ada sapaan kedua.)
  if (order.driverId !== driver.id) {
    await sendDriverGreetingMessage({ orderId: order.id, driverId: driver.id });
  }

  // Titik awal driver dibekukan di sini: rute driver → penumpang dipakai peta
  // penumpang apa adanya, jadi garisnya tidak berubah-ubah saat driver bergerak.
  await warmOrderRoute(
    { ...order, driverId: driver.id },
    'pickup',
    driver.lastLat !== null && driver.lastLng !== null ? { lat: driver.lastLat, lng: driver.lastLng } : null,
  );

  return getOrderDetail(order.id);
}

/**
 * Driver menolak sebuah order dari daftar "order di sekitar" atau dari tawaran gelombang.
 *
 * Order tetap milik penumpang dan **tidak** berubah status: menolak bukan membatalkan. Tiga hal
 * yang terjadi: penolakan dicatat sehingga driver ini tidak ditawari lagi untuk order yang sama,
 * penalti skor menolak bila tawarannya sedang aktif (sekali — idempoten), dan kartunya dihapus
 * dari aplikasi driver yang menolak.
 */
export async function driverDeclineOrder(input: {
  driverId: string;
  orderId: string;
}): Promise<void> {
  const [driver] = await db.select().from(drivers).where(eq(drivers.id, input.driverId)).limit(1);
  if (!driver || driver.status !== 'active') {
    throw businessError('DRIVER_NOT_ACTIVE', 'Akun driver belum aktif sehingga belum bisa menolak order.');
  }

  const [order] = await db.select().from(orders).where(eq(orders.id, input.orderId)).limit(1);
  if (!order) {
    throw notFound('Order tidak ditemukan.');
  }

  // Order sudah diambil driver lain / dibatalkan: tidak ada yang perlu ditolak. Tetap 409 supaya
  // aplikasi tahu kartunya memang harus hilang (dan tidak mencoba lagi).
  if (!isAvailableOrder(order.status, order.driverId)) {
    throw conflict('ORDER_INVALID_STATUS', 'Order ini sudah tidak bisa ditolak.');
  }

  await recordOfferDeclinedOrExcluded({ orderId: order.id, driverId: driver.id });
  await publishOrderOfferRemovedForDriver(order.id, driver.id);
}

/**
 * Driver menyelesaikan perjalanan (`trip_started → completed`).
 *
 * Kenapa bukan `transitionOrder` langsung: untuk order **tunai**, penumpang sudah
 * membayar ke driver, sehingga biaya layanan platform harus ditagih ke saldo driver.
 * Tagihan itu dikerjakan **sebelum** transisi supaya saldo yang kurang berhenti dengan
 * `DRIVER_BALANCE_INSUFFICIENT` saat order masih `trip_started` — bukan setelah order
 * selesai dan uangnya menggantung. Status lain sengaja dibiarkan jatuh ke
 * `transitionOrder` agar pesan `ORDER_INVALID_STATUS`-nya tetap satu sumber.
 */
export async function completeOrderByDriver(input: {
  driverId: string;
  orderId: string;
}): Promise<OrderDetailDTO> {
  const order = await driverCanActOnOrder(input.orderId, input.driverId);

  if (order.status === 'trip_started' && order.paymentMethod === 'cash') {
    await chargeDriverPlatformFeeForCashOrder(order.id);
  }

  await transitionOrder(
    order.id,
    'completed',
    { type: 'driver', id: input.driverId },
    { note: 'Perjalanan selesai' },
  );

  return getOrderDetail(order.id);
}

/**
 * Tombol "sudah sampai" di aplikasi driver: driver tiba di titik jemput lalu
 * pengantaran langsung dimulai (`trip_started`). Transisi tetap dijalankan satu
 * per satu lewat `transitionOrder` supaya state machine dan order_events utuh
 * (driver_assigned → driver_arriving → driver_arrived → trip_started).
 *
 * Idempoten: kalau order sudah `trip_started`, panggilan ulang tidak mengubah apa pun.
 */
export async function completePickupAndStartTrip(input: {
  driverId: string;
  orderId: string;
}): Promise<OrderDetailDTO> {
  const actor: OrderActor = { type: 'driver', id: input.driverId };
  let order = await driverCanActOnOrder(input.orderId, input.driverId);

  if (order.status === 'driver_assigned') {
    order = await transitionOrder(order.id, 'driver_arriving', actor, { note: 'Driver menuju titik jemput' });
  }

  if (order.status === 'driver_arriving') {
    order = await transitionOrder(order.id, 'driver_arrived', actor, { note: 'Driver sudah sampai di titik jemput' });
  }

  if (order.status === 'driver_arrived') {
    order = await transitionOrder(order.id, 'trip_started', actor, { note: 'Pengantaran dimulai' });
  }

  if (order.status !== 'trip_started') {
    throw conflict(
      'ORDER_INVALID_STATUS',
      `Order berstatus ${order.status} tidak bisa memulai pengantaran.`,
      { status: order.status },
    );
  }

  // Rute jemput → tujuan disiapkan begitu pengantaran mulai supaya peta driver
  // dan penumpang menggambar garis yang sama.
  await warmOrderRoute(order, 'trip');

  return getOrderDetail(order.id);
}

/** Kandidat diambil lebih dulu lalu disaring radius di memori (skala kota, aman). */
const OFFER_CANDIDATE_LIMIT = 50;

export async function listAvailableOrdersForDriver(input: {
  driverId?: string | undefined;
  lat?: number | undefined;
  lng?: number | undefined;
  radiusMeters: number;
  limit: number;
}): Promise<{ items: DriverOfferDTO[]; hasMore: boolean }> {
  // Jenis kendaraan driver menentukan layanan yang boleh ia lihat: order mobil tidak pernah
  // muncul di daftar driver motor (dan sebaliknya). Tanpa `driverId` (pemanggil internal),
  // semua layanan yang dikenal tetap dipertimbangkan.
  let offerableServices: ServiceType[] = [...SERVICE_TYPES];

  if (input.driverId) {
    const [driver] = await db
      .select({ vehicleType: drivers.vehicleType })
      .from(drivers)
      .where(eq(drivers.id, input.driverId))
      .limit(1);

    offerableServices = driver ? serviceTypesForVehicle(driver.vehicleType) : [];
  }

  if (offerableServices.length === 0) return { items: [], hasMore: false };

  const rows = await orderListQuery()
    .where(
      and(
        or(eq(orders.status, 'pending'), eq(orders.status, 'searching_driver')),
        isNull(orders.driverId),
        inArray(orders.serviceType, offerableServices),
        // Satu-satunya tawaran yang disembunyikan dari penerimanya: yang **pernah menolak**.
        // Tawaran yang belum dijawab (baris `offered`, termasuk yang jendelanya sudah lewat)
        // tetap tampil selama ordernya masih terbuka — ordernya juga terlihat di daftar ini
        // oleh semua driver lain di radius yang tak pernah ditawari, jadi menyembunyikannya
        // hanya dari penerima tawaran membuat ketukan notifikasi menunjuk daftar kosong.
        // Aturan "jangan tawarkan lagi" tetap dipegang gelombang & siaran radius
        // (`selectOfferRecipients`), bukan di jalur daftar.
        input.driverId
          ? notExists(
              db
                .select({ id: orderOffers.id })
                .from(orderOffers)
                .where(
                  and(
                    eq(orderOffers.orderId, orders.id),
                    eq(orderOffers.driverId, input.driverId),
                    eq(orderOffers.status, 'declined'),
                  ),
                ),
            )
          : undefined,
      ),
    )
    .orderBy(asc(orders.createdAt), asc(orders.id))
    .limit(OFFER_CANDIDATE_LIMIT);

  // Jendela tawaran yang masih berlaku untuk driver ini (baris `offered` yang belum lewat).
  // Disertakan supaya kartu dari snapshot menghitung mundur dan menghilang tepat waktu,
  // sama dengan payload kanal `order.available` — bukan kartu tanpa jendela yang tertinggal.
  const now = new Date();
  const liveExpiries = new Map<string, Date>();

  if (input.driverId && rows.length > 0) {
    const live = await db
      .select({ orderId: orderOffers.orderId, expiresAt: orderOffers.expiresAt })
      .from(orderOffers)
      .where(
        and(
          eq(orderOffers.driverId, input.driverId),
          inArray(
            orderOffers.orderId,
            rows.map((row) => row.order.id),
          ),
          eq(orderOffers.status, 'offered'),
          gt(orderOffers.expiresAt, now),
        ),
      );

    for (const entry of live) liveExpiries.set(entry.orderId, entry.expiresAt);
  }

  const hasPosition = typeof input.lat === 'number' && typeof input.lng === 'number';

  const scored = rows.map((row) => ({
    row,
    distance: hasPosition
      ? distanceMeters(
          { lat: input.lat as number, lng: input.lng as number },
          { lat: row.order.pickupLat, lng: row.order.pickupLng },
        )
      : null,
  }));

  // Entri tanpa posisi (`distance === null`) tidak lagi lolos: driver yang lokasinya belum
  // diketahui tidak boleh melihat kandidat (sejalan dengan penegakan di `driverAcceptOrder`).
  const inRadius = scored.filter((entry) => isWithinOfferRadius(entry.distance, input.radiusMeters));

  inRadius.sort((a, b) =>
    a.distance !== null && b.distance !== null
      ? a.distance - b.distance
      : a.row.order.createdAt.getTime() - b.row.order.createdAt.getTime(),
  );

  const page = inRadius.slice(0, input.limit);

  return {
    items: page.map((entry) => {
      const refs = toRefs(entry.row);
      return {
        ...toOrderDTO(entry.row.order, refs),
        customer: refs.customer ? { id: refs.customer.id, name: refs.customer.name } : null,
        distance_to_pickup_meters: entry.distance,
        expires_at: liveExpiries.get(entry.row.order.id)?.toISOString() ?? null,
      };
    }),
    hasMore: inRadius.length > input.limit,
  };
}
