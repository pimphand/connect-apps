import { and, desc, eq, isNotNull, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { driverWallets, drivers, orders } from '@/db/schema';
import type { StaffRole } from '@/lib/auth/rbac';
import { businessError, conflict, notFound } from '@/lib/http/errors';
import { checkOfferRadius, type OfferRadiusReason } from '@/lib/offer-radius';
import {
  SIMULATION_ARRIVAL_METERS,
  SIMULATION_SPEED_MPS,
  SIMULATION_TICK_MS,
  simulationStageForStatus,
  simulationStepNumber,
  type SimulationStage,
} from '@/lib/simulation';
import { CHANNEL_TICKET_HEADER } from '@/realtime/channel-ticket';
import { channelPathFor } from '@/realtime/channels';
import { BOOKING_PAYMENT_METHODS, SERVICE_TYPES } from '@/types/orders';
import {
  CHANNEL_HEARTBEAT_SECONDS,
  CHANNEL_PROTOCOL_VERSION,
  STAFF_REQUESTS_CHANNEL_KEY,
} from '@/types/realtime';
import type { RoutePoint } from '@/types/routes';

import { recordAudit } from './audit.service';
import {
  getOrderMessageImage,
  listOrderMessages,
  sendOrderImageMessage,
  sendOrderMessage,
  type ChatMessagePage,
} from './chat.service';
import { listCustomers } from './customer.service';
import { recordDriverLocation, setDriverAvailability } from './driver.service';
import { notifyDriverTestPush } from './push.service';
import {
  driverSettlementForOrder,
  getDriverBalance,
  listDriverLedger,
  platformFeeForOrder,
  previewDriverSettlement,
  topUpDriverWallet,
  type DriverLedgerEntryDTO,
} from './driver-wallet.service';
import {
  assignDriverToOrder,
  cancelOrderByStaff,
  completeOrderByDriver,
  completePickupAndStartTrip,
  getOrderDetail,
  placeOrderForCustomer,
  transitionOrder,
  type CreateOrderInput,
  type OrderActor,
} from './order.service';
import { creditWallet, getWalletBalance } from './payment.service';
import { resolveOrderRoute, routeLegForStatus, warmOrderRoute } from './route.service';
import { getOfferRadiusMeters } from './settings.service';
import type { OrderDetailDTO, OrderRouteDTO, OrderRow, RouteProgressDTO } from './dto';
import type { ChatMessageDTO } from '@/types/chat';

/**
 * Halaman `/simulasi`: menjalankan perjalanan lengkap dari dashboard.
 *
 * Kenapa ada: aplikasi penumpang & driver belum tentu terpasang di perangkat orang yang
 * sedang mengetes, tetapi seluruh rantai (order → ACC → pergerakan driver → jemput →
 * antar → uang) perlu bisa diperagakan dan diperiksa. Simulasi memakai **jalur yang sama**
 * dengan klien asli — `placeOrderForCustomer`, `assignDriverToOrder`, `transitionOrder`,
 * `completePickupAndStartTrip`, `completeOrderByDriver` — sehingga yang diuji memang
 * perilaku produksi, bukan salinan logika.
 *
 * Yang tidak dilakukan simulasi: menghitung waktu sendiri. Posisi driver dilaporkan oleh
 * browser (lihat src/lib/simulation.ts) dan diperlakukan persis seperti laporan aplikasi
 * driver: disimpan, lalu disiarkan lewat kanal realtime.
 */

/** Nama orang yang dianggap melakukan aksi atas nama penumpang/driver di log simulasi. */
const SIMULATION_NOTE_PREFIX = 'Simulasi';

/** Titik pangkal peta kalau data belum punya koordinat apa pun (Bandung, kota seed). */
const FALLBACK_CENTER: RoutePoint = { lat: -6.9175, lng: 107.6191 };

export interface SimulationDriverOptionDTO {
  id: string;
  name: string;
  phone: string;
  plate_number: string;
  vehicle_type: string;
  is_online: boolean;
  balance: number;
  /** Posisi terakhir yang diketahui — dipakai sebagai titik awal default driver. */
  last_lat: number | null;
  last_lng: number | null;
}

export interface SimulationCenterDTO extends RoutePoint {
  /** Dari mana titik ini diambil — supaya staf tahu kalau itu cuma cadangan. */
  source: 'driver' | 'order' | 'fallback';
}

/** Deskripsi kanal yang siap dipakai klien — bentuknya sama untuk semua jenis kanal. */
export interface SimulationChannelDTO {
  path: string;
  ticket_path: string;
  ticket_query_param: string;
  ticket_header: string;
  protocol_version: number;
  heartbeat_seconds: number;
}

export interface SimulationOptionsDTO {
  customers: { id: string; name: string; email: string; phone: string; balance: number }[];
  drivers: SimulationDriverOptionDTO[];
  default_center: SimulationCenterDTO;
  service_types: readonly string[];
  payment_methods: readonly string[];
  speed_mps: number;
  tick_ms: number;
  arrival_meters: number;
  /**
   * Radius tawaran yang **sedang berlaku** (dari pengaturan dashboard) — dipakai peta
   * simulasi untuk menggambar lingkaran jangkauan tiap driver. Dibaca sekali per snapshot
   * lewat `getOfferRadiusMeters()`, jadi peta tidak pernah memakai angka yang berbeda dari
   * yang dipakai penegakan order.
   */
  offer_radius_meters: number;
  /**
   * Kanal feed permintaan masuk. Halaman ini **tidak** menyegarkan daftarnya berkala:
   * ia menyambung ke kanal ini, dan setiap `request.available`/`request.removed` yang
   * datang langsung mengubah daftarnya.
   */
  requests_channel: SimulationChannelDTO;
}

/**
 * Titik pangkal peta: posisi driver terakhir yang diketahui → titik jemput order terbaru →
 * konstanta cadangan. Diambil dari data, bukan dipaku ke satu kota, supaya peta tidak
 * salah kota hanya karena konfigurasi.
 */
async function resolveDefaultCenter(): Promise<SimulationCenterDTO> {
  const [driverPosition] = await db
    .select({ lat: drivers.lastLat, lng: drivers.lastLng })
    .from(drivers)
    .where(
      and(
        isNotNull(drivers.lastLat),
        isNotNull(drivers.lastLng),
        sql`${drivers.deletedAt} IS NULL`,
      ),
    )
    .orderBy(desc(drivers.lastSeenAt))
    .limit(1);

  if (
    driverPosition?.lat !== null &&
    driverPosition?.lat !== undefined &&
    driverPosition.lng !== null
  ) {
    return { lat: driverPosition.lat, lng: driverPosition.lng, source: 'driver' };
  }

  const [orderPosition] = await db
    .select({ lat: orders.pickupLat, lng: orders.pickupLng })
    .from(orders)
    .orderBy(desc(orders.createdAt))
    .limit(1);

  if (orderPosition) {
    return { lat: orderPosition.lat, lng: orderPosition.lng, source: 'order' };
  }

  return { ...FALLBACK_CENTER, source: 'fallback' };
}

export async function getSimulationOptions(): Promise<SimulationOptionsDTO> {
  const [customers, driverRows, defaultCenter, offerRadiusMeters] = await Promise.all([
    listCustomers({ limit: 50 }),
    db
      .select({
        id: drivers.id,
        name: drivers.name,
        phone: drivers.phone,
        plateNumber: drivers.plateNumber,
        vehicleType: drivers.vehicleType,
        isOnline: drivers.isOnline,
        lastLat: drivers.lastLat,
        lastLng: drivers.lastLng,
        balance: driverWallets.balance,
      })
      .from(drivers)
      .leftJoin(driverWallets, eq(driverWallets.driverId, drivers.id))
      .where(and(eq(drivers.status, 'active'), sql`${drivers.deletedAt} IS NULL`))
      .orderBy(drivers.name),
    resolveDefaultCenter(),
    getOfferRadiusMeters(),
  ]);

  return {
    customers: customers.items.map((customer) => ({
      id: customer.id,
      name: customer.name,
      email: customer.email,
      phone: customer.phone,
      balance: customer.balance,
    })),
    drivers: driverRows.map((row) => ({
      id: row.id,
      name: row.name,
      phone: row.phone,
      plate_number: row.plateNumber,
      vehicle_type: row.vehicleType,
      is_online: row.isOnline,
      balance: row.balance ?? 0,
      last_lat: row.lastLat,
      last_lng: row.lastLng,
    })),
    default_center: defaultCenter,
    service_types: SERVICE_TYPES,
    payment_methods: BOOKING_PAYMENT_METHODS,
    speed_mps: SIMULATION_SPEED_MPS,
    tick_ms: SIMULATION_TICK_MS,
    arrival_meters: SIMULATION_ARRIVAL_METERS,
    offer_radius_meters: offerRadiusMeters,
    requests_channel: {
      path: channelPathFor('staff-requests', STAFF_REQUESTS_CHANNEL_KEY),
      ticket_path: '/api/v1/admin/simulation/requests/channel-ticket',
      ticket_query_param: 'ticket',
      ticket_header: CHANNEL_TICKET_HEADER,
      protocol_version: CHANNEL_PROTOCOL_VERSION,
      heartbeat_seconds: CHANNEL_HEARTBEAT_SECONDS,
    },
  };
}

/**
 * Menyiapkan armada di halaman `/simulasi`: mengonlinekan driver dan/atau memindahkan
 * posisi terakhirnya tanpa membuat order.
 *
 * Kenapa perlu: peta simulasi menampilkan **semua** driver beserta lingkaran radius
 * tawarannya, dan staf perlu bisa menempatkan tiap driver di titik yang diinginkan serta
 * menyatakan siapa yang online — sama seperti driver menekan "Online" di aplikasinya.
 *
 * Dua hal itu memakai jalur yang sudah ada, bukan salinannya: posisi lewat
 * `recordDriverLocation` (menyiarkan `driver.location` ke order yang sedang dijalani, persis
 * seperti laporan aplikasi driver) dan status online lewat `setDriverAvailability` (aturan
 * `DRIVER_NOT_ACTIVE` yang sama). Yang ditambahkan hanyalah pembacaan state sebelum
 * perubahan supaya audit memuat before → after dan supaya memindahkan posisi tidak
 * diam-diam mengubah status online.
 */
export async function updateSimulationDriver(input: {
  staffId: string;
  driverId: string;
  isOnline?: boolean | undefined;
  position?: RoutePoint | undefined;
  ip: string | null;
}): Promise<{
  id: string;
  is_online: boolean;
  last_lat: number | null;
  last_lng: number | null;
}> {
  const [current] = await db
    .select({ isOnline: drivers.isOnline, lastLat: drivers.lastLat, lastLng: drivers.lastLng })
    .from(drivers)
    .where(and(eq(drivers.id, input.driverId), sql`${drivers.deletedAt} IS NULL`))
    .limit(1);

  if (!current) throw notFound('Driver tidak ditemukan.');

  if (input.isOnline !== undefined) {
    await setDriverAvailability({
      driverId: input.driverId,
      isOnline: input.isOnline,
      ...(input.position ? { lat: input.position.lat, lng: input.position.lng } : {}),
    });
  } else if (input.position) {
    await recordDriverLocation({
      driverId: input.driverId,
      lat: input.position.lat,
      lng: input.position.lng,
    });
  }

  const nextOnline = input.isOnline ?? current.isOnline;
  const nextLat = input.position?.lat ?? current.lastLat;
  const nextLng = input.position?.lng ?? current.lastLng;

  await recordAudit({
    staffUserId: input.staffId,
    action: 'driver.simulate_state',
    entityType: 'driver',
    entityId: input.driverId,
    before: { is_online: current.isOnline, last_lat: current.lastLat, last_lng: current.lastLng },
    after: { is_online: nextOnline, last_lat: nextLat, last_lng: nextLng },
    ip: input.ip,
  });

  return { id: input.driverId, is_online: nextOnline, last_lat: nextLat, last_lng: nextLng };
}

/**
 * Mengirim satu notifikasi percobaan ke perangkat seorang driver.
 *
 * Halaman `/simulasi` sudah bisa menyalakan driver dan membuat order, jadi langkah berikutnya
 * yang selalu dipertanyakan staf adalah "kenapa notifikasinya tidak muncul di HP itu?".
 * Jawabannya ada di server — `DriverPushResult` memisahkan tiga sebab yang berbeda: kredensial
 * FCM belum diisi (`configured: false`), driver belum punya perangkat terdaftar
 * (`device_count: 0`), atau pengirimannya ditolak (`delivered < device_count`).
 *
 * Hasilnya dicatat di audit (`driver.push_test`) supaya jejaknya bisa diperiksa belakangan.
 * Selalu dituliskan, termasuk saat belum dikonfigurasi — justru itu informasi yang dicari.
 */
export async function sendSimulationTestPush(input: {
  staffId: string;
  driverId: string;
  ip: string | null;
}): Promise<{
  configured: boolean;
  device_count: number;
  delivered: number;
}> {
  const [driver] = await db
    .select({ id: drivers.id })
    .from(drivers)
    .where(and(eq(drivers.id, input.driverId), sql`${drivers.deletedAt} IS NULL`))
    .limit(1);

  if (!driver) throw notFound('Driver tidak ditemukan.');

  const result = await notifyDriverTestPush({ driverId: input.driverId });

  await recordAudit({
    staffUserId: input.staffId,
    action: 'driver.push_test',
    entityType: 'driver',
    entityId: input.driverId,
    after: {
      configured: result.configured,
      device_count: result.deviceCount,
      delivered: result.delivered,
    },
    ip: input.ip,
  });

  return {
    configured: result.configured,
    device_count: result.deviceCount,
    delivered: result.delivered,
  };
}

/**
 * Satu driver di daftar "siapa yang bisa mengambil pesanan ini".
 *
 * `distance_meters` tetap dibawa walau tidak layak — operator perlu tahu seberapa jauh, bukan
 * hanya "tidak bisa". `reason` memakai nama yang sama dengan penegakan di `driverAcceptOrder`.
 */
export interface SimulationEligibleDriverDTO {
  driver_id: string;
  name: string;
  plate_number: string;
  is_online: boolean;
  distance_meters: number | null;
  eligible: boolean;
  reason: 'ok' | OfferRadiusReason;
}

/**
 * Daftar driver yang **bisa mengambil** satu order, dihitung dengan aturan yang sama persis
 * dengan `driverAcceptOrder` (`checkOfferRadius` + driver aktif), bukan perkiraan dari sisi klien.
 *
 * Dipakai halaman `/simulasi` supaya staf langsung tahu siapa saja yang layak ketika sebuah
 * pesanan masuk — termasuk yang ditolak beserta alasannya (posisi belum ada, posisi basi, atau
 * di luar radius). Urutannya: yang layak lebih dulu, lalu terdekat.
 */
export async function listEligibleDriversForSimulationOrder(orderId: string): Promise<{
  order_id: string;
  status: OrderRow['status'];
  radius_meters: number;
  drivers: SimulationEligibleDriverDTO[];
}> {
  const order = await loadSimulationOrder(orderId);

  const rows = await db
    .select({
      id: drivers.id,
      name: drivers.name,
      plateNumber: drivers.plateNumber,
      isOnline: drivers.isOnline,
      lastLat: drivers.lastLat,
      lastLng: drivers.lastLng,
      lastSeenAt: drivers.lastSeenAt,
    })
    .from(drivers)
    .where(and(eq(drivers.status, 'active'), sql`${drivers.deletedAt} IS NULL`))
    .orderBy(drivers.name);

  const radiusMeters = await getOfferRadiusMeters();
  const now = new Date();

  const evaluated: SimulationEligibleDriverDTO[] = rows.map((row) => {
    const check = checkOfferRadius({
      position: { lat: row.lastLat, lng: row.lastLng, lastSeenAt: row.lastSeenAt },
      pickup: { lat: order.pickupLat, lng: order.pickupLng },
      now,
      radiusMeters,
    });

    return {
      driver_id: row.id,
      name: row.name,
      plate_number: row.plateNumber,
      is_online: row.isOnline,
      distance_meters: check.distanceMeters,
      eligible: check.ok,
      reason: check.ok ? 'ok' : check.reason,
    };
  });

  evaluated.sort((a, b) => {
    if (a.eligible !== b.eligible) return a.eligible ? -1 : 1;
    return (
      (a.distance_meters ?? Number.POSITIVE_INFINITY) -
      (b.distance_meters ?? Number.POSITIVE_INFINITY)
    );
  });

  return {
    order_id: order.id,
    status: order.status,
    radius_meters: radiusMeters,
    drivers: evaluated,
  };
}

export async function loadSimulationOrder(orderId: string): Promise<OrderRow> {
  const [order] = await db.select().from(orders).where(eq(orders.id, orderId)).limit(1);
  if (!order) throw notFound('Order tidak ditemukan.');
  return order;
}

export interface SimulationMoneyDTO {
  /** `preview` = belum diselesaikan (angka perkiraan), `settled` = sudah dibukukan. */
  settlement_state: 'preview' | 'settled';
  payment_method: string;
  platform_fee: number;
  paid_amount: number;
  customer_balance: number;
  customer_balance_after: number;
  driver_balance: number;
  driver_balance_after: number;
  driver_earning: number;
  driver_charge: number;
  /** false = saldo driver tidak cukup menanggung biaya layanan order tunai. */
  sufficient: boolean;
}

export interface SimulationStateDTO {
  order: OrderDetailDTO;
  stage: SimulationStage;
  current_step: number | null;
  route: OrderRouteDTO | null;
  progress: RouteProgressDTO | null;
  driver_location: { lat: number; lng: number; updated_at: string } | null;
  money: SimulationMoneyDTO | null;
  driver_ledger: DriverLedgerEntryDTO[];
  /** Kanal order yang sedang dijalankan; `requests_channel` ada di `getSimulationOptions`. */
  channel: SimulationChannelDTO;
  server_time: string;
}

/**
 * Perhitungan uang untuk halaman. Sebelum selesai angkanya **perkiraan** (dihitung dari
 * tarif order), sesudah selesai angkanya **dibaca dari ledger** — kalau dihitung ulang,
 * saldo setelah penyelesaian akan terlihat seperti akan ditambah lagi.
 */
async function buildMoney(order: OrderRow): Promise<SimulationMoneyDTO | null> {
  if (!order.driverId) return null;

  const driverBalance = await getDriverBalance(order.driverId);
  const customerBalance = await getWalletBalance(order.customerId);

  if (order.status === 'completed') {
    const settled = await driverSettlementForOrder(order.id);

    return {
      settlement_state: 'settled',
      payment_method: order.paymentMethod,
      platform_fee: await platformFeeForOrder(order),
      paid_amount: order.total,
      customer_balance: customerBalance,
      customer_balance_after: customerBalance,
      driver_balance: driverBalance,
      driver_balance_after: driverBalance,
      driver_earning: settled.earning,
      driver_charge: settled.charge,
      sufficient: true,
    };
  }

  const preview = await previewDriverSettlement(order.id);

  return {
    settlement_state: 'preview',
    payment_method: preview.payment_method,
    platform_fee: preview.platform_fee,
    paid_amount: preview.paid_amount,
    customer_balance: customerBalance,
    customer_balance_after:
      preview.payment_method === 'connectpay'
        ? Math.max(customerBalance - preview.paid_amount, 0)
        : customerBalance,
    driver_balance: preview.driver_balance,
    driver_balance_after: preview.driver_balance_after,
    driver_earning: preview.driver_earning,
    driver_charge: preview.driver_charge,
    sufficient: preview.sufficient,
  };
}

export async function getSimulationState(orderId: string): Promise<SimulationStateDTO> {
  const order = await loadSimulationOrder(orderId);
  const detail = await getOrderDetail(orderId);
  const stage = simulationStageForStatus(order.status);

  const resolved = await resolveOrderRoute({
    order,
    leg: routeLegForStatus(order.status),
    includePoints: true,
  });

  const [money, ledger, driverLocation] = await Promise.all([
    buildMoney(order),
    order.driverId
      ? listDriverLedger({ driverId: order.driverId, limit: 10 }).then((page) => page.items)
      : Promise.resolve([]),
    order.driverId
      ? db
          .select({ lat: drivers.lastLat, lng: drivers.lastLng, seenAt: drivers.lastSeenAt })
          .from(drivers)
          .where(eq(drivers.id, order.driverId))
          .limit(1)
          .then((rows) => {
            const row = rows[0];
            if (!row || row.lat === null || row.lng === null) return null;
            return {
              lat: row.lat,
              lng: row.lng,
              updated_at: (row.seenAt ?? new Date()).toISOString(),
            };
          })
      : Promise.resolve(null),
  ]);

  return {
    order: detail,
    stage,
    current_step: simulationStepNumber(stage),
    route: resolved?.route ?? null,
    progress: resolved?.progress ?? null,
    driver_location: driverLocation,
    money,
    driver_ledger: ledger,
    channel: {
      path: `/api/v1/orders/${order.id}/channel`,
      ticket_path: `/api/v1/admin/orders/${order.id}/channel-ticket`,
      ticket_query_param: 'ticket',
      ticket_header: CHANNEL_TICKET_HEADER,
      protocol_version: CHANNEL_PROTOCOL_VERSION,
      heartbeat_seconds: CHANNEL_HEARTBEAT_SECONDS,
    },
    server_time: new Date().toISOString(),
  };
}

/**
 * Menempelkan simulasi ke satu permintaan penumpang.
 *
 * Divalidasi di server, bukan hanya di UI: permintaan yang sudah punya driver atau sudah
 * selesai tidak boleh "diambil" kembali — dua staf yang membuka halaman bersamaan hanya
 * boleh memiliki satu pemenang.
 */
export async function attachSimulationRequest(input: {
  staffId: string;
  orderId: string;
  ip: string | null;
}): Promise<SimulationStateDTO> {
  const order = await loadSimulationOrder(input.orderId);

  if (order.driverId !== null) {
    throw conflict(
      'ORDER_ALREADY_ASSIGNED',
      'Permintaan ini sudah punya driver — pilih yang lain.',
      {
        driver_id: order.driverId,
      },
    );
  }

  if (!(SIMULATABLE_STATUSES as readonly string[]).includes(order.status)) {
    throw conflict(
      'ORDER_INVALID_STATUS',
      `Permintaan berstatus ${order.status} tidak bisa disimulasikan lagi.`,
      { status: order.status },
    );
  }

  await recordAudit({
    staffUserId: input.staffId,
    action: 'order.simulate_attach',
    entityType: 'order',
    entityId: order.id,
    after: { status: order.status, customer_id: order.customerId },
    ip: input.ip,
  });

  return getSimulationState(order.id);
}

export interface CreateSimulationOrderInput extends CreateOrderInput {
  customerId: string;
}

/**
 * Langkah 1: permintaan perjalanan atas nama penumpang.
 *
 * Memakai jalur order yang sama dengan aplikasi penumpang (tarif dihitung server, voucher
 * divalidasi, satu order aktif per penumpang, baris `payments` dibuat). Yang berbeda hanya
 * pembatasan laju: kuota penumpang tidak berlaku untuk staf yang memakai halaman ini.
 */
export async function createSimulationOrder(input: {
  staff: { id: string; role: StaffRole };
  order: CreateSimulationOrderInput;
  ip: string | null;
}): Promise<SimulationStateDTO> {
  const created = await placeOrderForCustomer(
    input.order.customerId,
    {
      serviceType: input.order.serviceType,
      pickup: input.order.pickup,
      drop: input.order.drop,
      paymentMethod: input.order.paymentMethod,
      voucherCode: input.order.voucherCode,
    },
    { rateLimit: false },
  );

  await recordAudit({
    staffUserId: input.staff.id,
    action: 'order.simulate_create',
    entityType: 'order',
    entityId: created.id,
    after: {
      customer_id: input.order.customerId,
      service_type: input.order.serviceType,
      payment_method: input.order.paymentMethod,
      total: created.total,
    },
    ip: input.ip,
  });

  return getSimulationState(created.id);
}

const ASSIGNABLE_SIMULATION_STATUSES = ['pending', 'searching_driver', 'driver_assigned'] as const;

/** Status yang boleh disimulasikan (belum ada driver dan belum berjalan). */
const SIMULATABLE_STATUSES = ['pending', 'searching_driver'] as const;

/**
 * Langkah 2: pilih driver, tentukan titik awalnya, lalu ACC permintaan penumpang.
 *
 * Urutannya penting: posisi driver disimpan **sebelum** order ditugaskan, karena rute
 * penjemputan dibekukan dari titik itu (`warmOrderRoute`). Rute penjemputan lama dibuang
 * lebih dulu supaya mengganti driver tidak meninggalkan garis dari titik driver sebelumnya.
 */
export async function assignSimulationDriver(input: {
  staff: { id: string; role: StaffRole };
  orderId: string;
  driverId: string;
  position: RoutePoint;
  ip: string | null;
}): Promise<SimulationStateDTO> {
  const order = await loadSimulationOrder(input.orderId);

  if (order.driverId !== null) {
    throw conflict('ORDER_ALREADY_ASSIGNED', 'Order ini sudah punya driver.', {
      driver_id: order.driverId,
    });
  }

  if (!(ASSIGNABLE_SIMULATION_STATUSES as readonly string[]).includes(order.status)) {
    throw conflict(
      'ORDER_INVALID_STATUS',
      `Order berstatus ${order.status} tidak bisa ditugaskan lagi.`,
      { status: order.status },
    );
  }

  await db
    .update(orders)
    .set({ pickupRoute: null, dropRoute: null, updatedAt: new Date() })
    .where(eq(orders.id, order.id));

  await recordDriverLocation({
    driverId: input.driverId,
    lat: input.position.lat,
    lng: input.position.lng,
  });

  await assignDriverToOrder({
    staff: input.staff,
    orderId: order.id,
    driverId: input.driverId,
    ip: input.ip,
  });

  const assigned = await loadSimulationOrder(order.id);
  await warmOrderRoute(assigned, 'pickup', input.position);

  return getSimulationState(order.id);
}

export interface MovementOutcome {
  status: OrderRow['status'];
  remaining_meters: number;
  arrived: boolean;
}

/**
 * Langkah 3 & 5: menerima laporan posisi driver dari mesin simulasi di browser.
 *
 * Sekaligus memajukan state machine seperti aplikasi driver asli:
 * `driver_assigned → driver_arriving` pada langkah pertama, lalu `→ driver_arrived` begitu
 * sisa jaraknya tinggal beberapa meter. Keduanya memakai `transitionOrder`, jadi
 * `order_events` dan siaran realtime tetap utuh — penumpang melihat status yang benar
 * tanpa tahu bahwa driver-nya digerakkan dari dashboard.
 */
export async function moveSimulationDriver(input: {
  orderId: string;
  position: RoutePoint;
}): Promise<MovementOutcome> {
  const order = await loadSimulationOrder(input.orderId);

  if (!order.driverId) {
    throw businessError('ORDER_HAS_NO_DRIVER', 'Tentukan driver beserta titik awalnya dulu.');
  }

  const stage = simulationStageForStatus(order.status);
  if (stage !== 'to_pickup' && stage !== 'to_drop') {
    throw conflict(
      'SIMULATION_NOT_MOVING',
      `Order berstatus ${order.status} tidak sedang bergerak.`,
      {
        status: order.status,
      },
    );
  }

  const actor: OrderActor = { type: 'driver', id: order.driverId };

  if (order.status === 'driver_assigned') {
    await transitionOrder(order.id, 'driver_arriving', actor, {
      note: `${SIMULATION_NOTE_PREFIX}: driver menuju titik jemput`,
    });
  }

  await recordDriverLocation({
    driverId: order.driverId,
    lat: input.position.lat,
    lng: input.position.lng,
  });

  const current = await loadSimulationOrder(order.id);
  // Leg mengikuti status order: penjemputan saat menuju titik jemput, perjalanan saat
  // pengantaran berjalan — jadi `remaining_meters` yang dibalas selalu soal leg aktif.
  const resolved = await resolveOrderRoute({
    order: current,
    leg: routeLegForStatus(current.status),
    driverPosition: input.position,
    includePoints: false,
  });

  const remaining = resolved?.progress?.remaining_meters ?? 0;
  const arrived = resolved?.progress ? remaining <= SIMULATION_ARRIVAL_METERS : false;

  if (current.status === 'driver_arriving' && arrived) {
    await transitionOrder(order.id, 'driver_arrived', actor, {
      note: `${SIMULATION_NOTE_PREFIX}: driver tiba di titik jemput`,
    });

    return { status: 'driver_arrived', remaining_meters: remaining, arrived: true };
  }

  return { status: current.status, remaining_meters: remaining, arrived };
}

/** Langkah 4: driver mengonfirmasi penjemputan lalu pengantaran dimulai. */
export async function confirmSimulationPickup(input: {
  orderId: string;
  staffId: string;
  ip: string | null;
}): Promise<SimulationStateDTO> {
  const order = await loadSimulationOrder(input.orderId);

  if (!order.driverId) {
    throw businessError('ORDER_HAS_NO_DRIVER', 'Tentukan driver beserta titik awalnya dulu.');
  }

  const before = order.status;
  await completePickupAndStartTrip({ driverId: order.driverId, orderId: order.id });

  await recordAudit({
    staffUserId: input.staffId,
    action: 'order.simulate_pickup',
    entityType: 'order',
    entityId: order.id,
    before: { status: before },
    after: { status: 'trip_started' },
    ip: input.ip,
  });

  return getSimulationState(order.id);
}

/**
 * Langkah 6: menyelesaikan perjalanan **dan** uangnya.
 *
 * Semua pembukuan ada di `completeOrderByDriver` → `settleOrderPayment`: ConnectPay
 * memotong saldo penumpang dan mengkredit driver `total − biaya layanan`, sedangkan order
 * tunai menagih biaya layanan ke saldo driver. Order tunai bersaldo kurang ditolak
 * (`DRIVER_BALANCE_INSUFFICIENT`) sebelum status berubah — staf bisa top up lalu ulang.
 */
export async function completeSimulation(input: {
  orderId: string;
  staffId: string;
  ip: string | null;
}): Promise<{
  state: SimulationStateDTO;
  settlement: {
    payment_method: string;
    platform_fee: number;
    driver_earning: number;
    driver_charge: number;
    customer_balance: number;
    driver_balance: number;
  };
}> {
  const order = await loadSimulationOrder(input.orderId);

  if (!order.driverId) {
    throw businessError('ORDER_HAS_NO_DRIVER', 'Tentukan driver beserta titik awalnya dulu.');
  }

  await completeOrderByDriver({ driverId: order.driverId, orderId: order.id });

  const state = await getSimulationState(order.id);

  await recordAudit({
    staffUserId: input.staffId,
    action: 'order.simulate_complete',
    entityType: 'order',
    entityId: order.id,
    before: { status: order.status },
    after: {
      status: 'completed',
      payment_method: state.money?.payment_method ?? order.paymentMethod,
      platform_fee: state.money?.platform_fee ?? 0,
      total: order.total,
    },
    ip: input.ip,
  });

  return {
    state,
    settlement: {
      payment_method: state.money?.payment_method ?? order.paymentMethod,
      platform_fee: state.money?.platform_fee ?? 0,
      driver_earning: state.money?.driver_earning ?? 0,
      driver_charge: state.money?.driver_charge ?? 0,
      customer_balance: state.money?.customer_balance ?? 0,
      driver_balance: state.money?.driver_balance ?? 0,
    },
  };
}

/** Membatalkan simulasi memakai jalur pembatalan staf yang sama dengan dashboard order. */
export async function cancelSimulation(input: {
  staff: { id: string; role: StaffRole };
  orderId: string;
  reason: string;
  ip: string | null;
}): Promise<SimulationStateDTO> {
  await cancelOrderByStaff({
    staff: input.staff,
    orderId: input.orderId,
    reason: input.reason,
    ip: input.ip,
  });

  return getSimulationState(input.orderId);
}

/**
 * Chat penumpang ↔ driver dari halaman `/simulasi` (langkah 3–6).
 *
 * Pesannya dikirim **atas nama driver yang ditugaskan**, bukan atas nama staf: halaman ini
 * memang berperan sebagai driver — ia yang menggerakkan posisi, mengonfirmasi penjemputan,
 * dan menyelesaikan perjalanan — dan percakapan order cuma punya dua pemilik, penumpang dan
 * driver (`docs/chat_api.md` §1). Menjadikan staf pihak ketiga berarti menambah peran di
 * enum `order_messages`, perubahan skema yang belum dibutuhkan. Efek yang diinginkan justru
 * ini: penumpang melihat pesan dari **nama drivernya**, seperti dari aplikasi driver asli.
 *
 * Karena itu aturannya pun tidak disalin di sini: `listOrderMessages`/`sendOrderMessage`
 * yang sama dipakai endpoint penumpang/driver, termasuk "Get menandai dibaca" (memancarkan
 * `chat.read` sebagai `driver`), syarat `ORDER_DRIVER_NOT_ASSIGNED`, dan penutupan
 * percakapan setelah perjalanan selesai (`CHAT_CLOSED`).
 */
async function simulationChatDriverId(orderId: string): Promise<string> {
  const order = await loadSimulationOrder(orderId);

  if (!order.driverId) {
    throw conflict(
      'ORDER_DRIVER_NOT_ASSIGNED',
      'Chat tersedia setelah driver di-ACC untuk order ini.',
    );
  }

  return order.driverId;
}

export async function listSimulationMessages(input: {
  orderId: string;
  cursor?: string | undefined;
  after?: string | undefined;
  limit?: string | number | undefined;
}): Promise<ChatMessagePage> {
  const driverId = await simulationChatDriverId(input.orderId);

  return listOrderMessages({
    orderId: input.orderId,
    viewer: { role: 'driver', id: driverId },
    cursor: input.cursor,
    after: input.after,
    limit: input.limit,
  });
}

export async function sendSimulationMessage(input: {
  orderId: string;
  staffId: string;
  body: string;
  ip: string | null;
}): Promise<ChatMessageDTO> {
  const driverId = await simulationChatDriverId(input.orderId);

  const message = await sendOrderMessage({
    orderId: input.orderId,
    viewer: { role: 'driver', id: driverId },
    body: input.body,
  });

  // Isi pesannya sudah tersimpan di `order_messages`; audit di sini mencatat siapa yang
  // menulis **atas nama siapa**, sama seperti jejak aksi simulasi yang lain.
  await recordAudit({
    staffUserId: input.staffId,
    action: 'order.simulate_message',
    entityType: 'order',
    entityId: input.orderId,
    after: {
      sender_role: 'driver',
      driver_id: driverId,
      message_id: message.id,
      body_length: input.body.length,
    },
    ip: input.ip,
  });

  return message;
}

/**
 * Kunci objek gambar satu pesan untuk halaman `/simulasi`.
 *
 * Dipakai endpoint gambar saat yang memintanya halaman dashboard (sesi cookie), bukan
 * aplikasi penumpang/driver (bearer token). Yang menentukan identitasnya tetap driver yang
 * ditugaskan pada order itu — sama dengan cara `/simulasi` membaca pesannya.
 */
export async function getSimulationMessageImage(input: {
  orderId: string;
  messageId: string;
}): Promise<{ key: string; mime: string }> {
  const driverId = await simulationChatDriverId(input.orderId);

  return getOrderMessageImage({
    orderId: input.orderId,
    viewer: { role: 'driver', id: driverId },
    messageId: input.messageId,
  });
}

/**
 * Mengirim gambar dari halaman `/simulasi` — cerminan `sendSimulationMessage`.
 *
 * Tetap ditulis atas nama **driver yang ditugaskan**, bukan atas nama staf: penumpang harus
 * melihat lawan bicara yang benar di layar chatnya. Yang membedakan jalur ini dari
 * `POST /orders/{id}/messages/image` hanyalah cara identitasnya didapat (sesi staf, bukan
 * bearer token) dan jejak auditnya.
 */
export async function sendSimulationImage(input: {
  orderId: string;
  staffId: string;
  bytes: Uint8Array;
  ip: string | null;
}): Promise<ChatMessageDTO> {
  const driverId = await simulationChatDriverId(input.orderId);

  const message = await sendOrderImageMessage({
    orderId: input.orderId,
    viewer: { role: 'driver', id: driverId },
    bytes: input.bytes,
  });

  await recordAudit({
    staffUserId: input.staffId,
    action: 'order.simulate_message',
    entityType: 'order',
    entityId: input.orderId,
    after: {
      kind: 'image',
      sender_role: 'driver',
      driver_id: driverId,
      message_id: message.id,
      image_bytes: message.image?.bytes ?? 0,
      image_mime: message.image?.mime ?? null,
    },
    ip: input.ip,
  });

  return message;
}

/** Top up manual: supaya driver bisa menanggung biaya layanan, atau penumpang bisa bayar ConnectPay. */
export async function topUpSimulationWallet(input: {
  staffId: string;
  target: 'driver' | 'customer';
  id: string;
  amount: number;
  ip: string | null;
}): Promise<{ target: string; id: string; balance: number }> {
  if (input.target === 'driver') {
    const summary = await topUpDriverWallet({ driverId: input.id, amount: input.amount });

    await recordAudit({
      staffUserId: input.staffId,
      action: 'driver.wallet_topup',
      entityType: 'driver',
      entityId: input.id,
      after: { amount: input.amount, balance: summary.balance, source: 'simulation' },
      ip: input.ip,
    });

    return { target: 'driver', id: input.id, balance: summary.balance };
  }

  const balanceBefore = await getWalletBalance(input.id);
  await creditWallet({ userId: input.id, amount: input.amount, reason: 'topup' });

  await recordAudit({
    staffUserId: input.staffId,
    action: 'customer.wallet_topup',
    entityType: 'user',
    entityId: input.id,
    before: { balance: balanceBefore },
    after: { balance: balanceBefore + input.amount, source: 'simulation' },
    ip: input.ip,
  });

  return { target: 'customer', id: input.id, balance: balanceBefore + input.amount };
}
