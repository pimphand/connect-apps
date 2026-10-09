import type { InferSelectModel } from 'drizzle-orm';

import type {
  auditLogs,
  driverDocuments,
  drivers,
  orderEvents,
  orderMessages,
  orderNotes,
  orderRatings,
  orders,
  payments,
  staffUsers,
  users,
  vouchers,
  walletLedger,
} from '@/db/schema';
import type { ChatMessageDTO, ChatMessageImageDTO } from '@/types/chat';
import type { OrderStatus } from '@/types/orders';

import {
  driverDocumentFileUrl,
  driverPhotoUrl,
  isStoredObjectKey,
  staffDriverDocumentFileUrl,
} from './driver-asset.service';
import { CANCELLABLE_STATUSES, STAFF_CANCELLABLE_STATUSES, nextStatuses } from '@/types/orders';
import { routeLegLabel, type RouteLeg, type RoutePoint, type RouteProgress, type RouteProvider, type StoredOrderRoute } from '@/types/routes';

export type OrderRow = InferSelectModel<typeof orders>;
export type OrderEventRow = InferSelectModel<typeof orderEvents>;
export type OrderNoteRow = InferSelectModel<typeof orderNotes>;
export type OrderMessageRow = InferSelectModel<typeof orderMessages>;
export type DriverRow = InferSelectModel<typeof drivers>;
export type DriverDocumentRow = InferSelectModel<typeof driverDocuments>;
export type CustomerRow = InferSelectModel<typeof users>;
export type StaffRow = InferSelectModel<typeof staffUsers>;
export type PaymentRow = InferSelectModel<typeof payments>;
export type VoucherRow = InferSelectModel<typeof vouchers>;
export type AuditLogRow = InferSelectModel<typeof auditLogs>;
export type WalletLedgerRow = InferSelectModel<typeof walletLedger>;
export type OrderRatingRow = InferSelectModel<typeof orderRatings>;

export interface OrderPartyDTO {
  id: string;
  name: string;
  phone: string;
}

export interface OrderDriverDTO extends OrderPartyDTO {
  vehicle_type: string;
  plate_number: string;
  status: DriverRow['status'];
  is_online: boolean;
  /** Rata-rata penilaian driver; `null` = belum ada penilaian sama sekali. */
  rating: number | null;
  /** Jumlah penilaian yang membentuk [rating]. */
  rating_count: number;
}

/** Penilaian penumpang untuk satu order (lihat docs/phase3_rating.md). */
export interface OrderRatingDTO {
  order_id: string;
  stars: number;
  comment: string | null;
  created_at: string;
}

/** Ringkasan penilaian seorang driver; dipakai aplikasi driver dan dashboard. */
export interface DriverRatingSummaryDTO {
  rating: number | null;
  rating_count: number;
}

export interface OrderLocationDTO {
  address: string;
  lat: number;
  lng: number;
}

export interface OrderDTO {
  id: string;
  code: string;
  status: OrderStatus;
  service_type: string;
  customer: OrderPartyDTO | null;
  driver: OrderDriverDTO | null;
  pickup: OrderLocationDTO;
  drop: OrderLocationDTO;
  distance_meters: number;
  fare: number;
  discount: number;
  total: number;
  voucher_code: string | null;
  payment_method: string;
  /** Penilaian penumpang untuk order ini; `null` = belum dinilai. */
  rating: OrderRatingDTO | null;
  cancel: { reason: string | null; by: string | null; at: string | null } | null;
  allowed_next_statuses: readonly OrderStatus[];
  /** Penumpang boleh membatalkan sendiri (tanpa `trip_started`). */
  can_cancel: boolean;
  /** Staf boleh membatalkan dari dashboard (termasuk `trip_started`). */
  can_cancel_staff: boolean;
  created_at: string;
  updated_at: string;
}

export interface OrderEventDTO {
  id: string;
  from_status: OrderStatus | null;
  to_status: OrderStatus;
  actor_type: string;
  actor_id: string | null;
  actor_name: string | null;
  note: string | null;
  created_at: string;
}

export interface OrderNoteDTO {
  id: string;
  staff_user_id: string;
  staff_name: string;
  body: string;
  created_at: string;
}

export interface OrderDetailDTO extends OrderDTO {
  timeline: OrderEventDTO[];
  notes: OrderNoteDTO[];
}

/**
 * Satu pesan chat untuk dikirim ke klien. `senderName` disuplai pemanggil karena nama
 * pemilik percakapan sudah dibaca sekali bersama order-nya (lihat chat.service.ts).
 *
 * `image` juga disuplai pemanggil, bukan dihitung di sini: URL-nya bergantung pada
 * konfigurasi bucket (lihat `toChatImageDTO`), dan file DTO ini sengaja tetap murni —
 * tidak menyentuh database, env, maupun binding Cloudflare.
 */
export function toChatMessageDTO(
  message: OrderMessageRow,
  senderName: string,
  image: ChatMessageImageDTO | null = null,
): ChatMessageDTO {
  return {
    id: message.id,
    order_id: message.orderId,
    sender_role: message.senderRole,
    sender_id: message.senderId,
    sender_name: senderName,
    body: message.body,
    image,
    read_at: message.readAt ? message.readAt.toISOString() : null,
    created_at: message.createdAt.toISOString(),
  };
}

/**
 * Tawaran order untuk aplikasi driver (`GET /api/v1/driver/orders/available`).
 * Sama dengan OrderDTO, kecuali customer hanya berisi `id` + `name` — nomor
 * telepon baru terbaca setelah order ditugaskan (privasi §5.4 dokumen driver) —
 * ditambah jarak titik jemput ke posisi pemanggil.
 */
export interface DriverOfferDTO extends Omit<OrderDTO, 'customer'> {
  customer: { id: string; name: string } | null;
  distance_to_pickup_meters: number | null;
  /**
   * Batas akhir jendela tawaran driver ini untuk order ini (ISO), **hanya** bila baris
   * `order_offers`-nya masih berlaku (`offered` dan belum lewat); `null` untuk order tanpa
   * jendela aktif (belum pernah ditawari, atau jendelanya sudah lewat).
   *
   * Isinya sama dengan `ChannelOrderOffer.expires_at`, jadi kartu dari snapshot ikut
   * menghitung mundur dan hilang tepat waktu — terlepas dari kanal datang lewat push,
   * kanal realtime, atau ketukan notifikasi (lihat `listAvailableOrdersForDriver`).
   */
  expires_at: string | null;
}

export type RoutePointDTO = RoutePoint;
export type RouteProgressDTO = RouteProgress;

export interface RouteGeometryDTO {
  type: 'LineString';
  /** GeoJSON: `[lng, lat]` per titik. */
  coordinates: [number, number][];
}

/**
 * Rute order untuk peta kedua aplikasi (lihat docs/route_tracking_flow.md).
 * `points`/`geometry` bernilai null kalau pemanggil memakai `include_route=false`
 * (snapshot lanjutan memakai geometri dari panggilan pertama).
 */
export interface OrderRouteDTO {
  order_id: string;
  status: OrderStatus;
  leg: RouteLeg;
  label: string;
  provider: RouteProvider;
  origin: RoutePointDTO;
  destination: RoutePointDTO;
  distance_meters: number;
  duration_seconds: number;
  computed_at: string;
  /** true = geometri lama yang tersimpan di order, false = baru dihitung. */
  cached: boolean;
  points: RoutePointDTO[] | null;
  geometry: RouteGeometryDTO | null;
}

/** Cara klien menyambung ke kanal WebSocket realtime untuk order ini. */
export interface OrderChannelInfoDTO {
  path: string;
  ticket_path: string;
  ticket_query_param: string;
  ticket_header: string;
  protocol_version: number;
  heartbeat_seconds: number;
}

/** Respons `POST /api/v1/orders/{id}/channel-ticket` (lihat docs/realtime_channel.md). */
export interface OrderChannelTicketDTO extends Omit<OrderChannelInfoDTO, 'path' | 'ticket_path'> {
  url: string;
  ticket: string;
  expires_in_seconds: number;
}

/** Posisi motor yang menempel di garis rute + sisa jarak/ETA. */
export interface OrderTrackDTO {
  order_id: string;
  status: OrderStatus;
  driver: OrderDriverDTO | null;
  driver_location: { lat: number; lng: number; updated_at: string } | null;
  route: OrderRouteDTO | null;
  progress: RouteProgressDTO | null;
  /** Kanal realtime (WebSocket) — sumber semua pembaruan setelah snapshot ini. */
  channel: OrderChannelInfoDTO;
}

export interface OrderRefs {
  customer: OrderPartyDTO | null;
  driver: OrderDriverDTO | null;
  voucherCode: string | null;
  /** Penilaian order ini; `null`/tidak diisi = belum dinilai. */
  rating?: OrderRatingDTO | null;
}

export function toOrderDTO(order: OrderRow, refs: OrderRefs): OrderDTO {
  return {
    id: order.id,
    code: order.code,
    status: order.status,
    service_type: order.serviceType,
    customer: refs.customer,
    driver: refs.driver,
    pickup: { address: order.pickupAddress, lat: order.pickupLat, lng: order.pickupLng },
    drop: { address: order.dropAddress, lat: order.dropLat, lng: order.dropLng },
    distance_meters: order.distanceMeters,
    fare: order.fare,
    discount: order.discount,
    total: order.total,
    voucher_code: refs.voucherCode,
    payment_method: order.paymentMethod,
    rating: refs.rating ?? null,
    cancel:
      order.status === 'cancelled'
        ? {
            reason: order.cancelReason,
            by: order.cancelledBy,
            at: order.cancelledAt ? order.cancelledAt.toISOString() : null,
          }
        : null,
    allowed_next_statuses: nextStatuses(order.status),
    can_cancel: CANCELLABLE_STATUSES.includes(order.status),
    can_cancel_staff: STAFF_CANCELLABLE_STATUSES.includes(order.status),
    created_at: order.createdAt.toISOString(),
    updated_at: order.updatedAt.toISOString(),
  };
}

export function toOrderRouteDTO(input: {
  orderId: string;
  status: OrderStatus;
  leg: RouteLeg;
  route: StoredOrderRoute;
  cached: boolean;
  includePoints: boolean;
}): OrderRouteDTO {
  const { route, includePoints } = input;

  return {
    order_id: input.orderId,
    status: input.status,
    leg: input.leg,
    label: routeLegLabel(input.leg),
    provider: route.provider,
    origin: route.origin,
    destination: route.destination,
    distance_meters: route.distance_meters,
    duration_seconds: route.duration_seconds,
    computed_at: route.computed_at,
    cached: input.cached,
    points: includePoints ? route.points : null,
    geometry: includePoints
      ? { type: 'LineString', coordinates: route.points.map((point) => [point.lng, point.lat]) }
      : null,
  };
}

export function toOrderEventDTO(event: OrderEventRow, actorName: string | null): OrderEventDTO {
  return {
    id: event.id,
    from_status: event.fromStatus,
    to_status: event.toStatus,
    actor_type: event.actorType,
    actor_id: event.actorId,
    actor_name: actorName,
    note: event.note,
    created_at: event.createdAt.toISOString(),
  };
}

export function toOrderNoteDTO(note: OrderNoteRow, staffName: string): OrderNoteDTO {
  return {
    id: note.id,
    staff_user_id: note.staffUserId,
    staff_name: staffName,
    body: note.body,
    created_at: note.createdAt.toISOString(),
  };
}

export interface DriverDTO {
  id: string;
  name: string;
  phone: string;
  vehicle_type: string;
  plate_number: string;
  /** Foto profil; `null` = belum pernah diunggah, jadi aplikasi memakai avatar bawaan. */
  photo_url: string | null;
  status: DriverRow['status'];
  is_online: boolean;
  last_seen_at: string | null;
  created_at: string;
  /** Rata-rata penilaian; `null` = belum ada penilaian. */
  rating: number | null;
  rating_count: number;
}

export interface DriverDocumentDTO {
  id: string;
  kind: DriverDocumentRow['kind'];
  file_url: string;
  verified_at: string | null;
  rejection_reason: string | null;
}

export interface DriverDetailDTO extends DriverDTO {
  location: { lat: number; lng: number } | null;
  documents: DriverDocumentDTO[];
  completed_orders: number;
  cancelled_orders: number;
  /**
   * Jumlah perangkat yang terdaftar untuk menerima notifikasi push.
   *
   * Dipakai staf untuk menjawab "kenapa notifikasinya tidak muncul": nol berarti server tidak
   * punya alamat tujuan sama sekali, dan penyebabnya ada di aplikasi (belum masuk ulang sejak
   * fitur ini ada, konfigurasi Firebase belum ada, atau izin notifikasi belum diberikan) —
   * bukan di pengiriman.
   */
  registered_devices: number;
}

export function toDriverDTO(
  driver: DriverRow,
  rating: DriverRatingSummaryDTO = EMPTY_DRIVER_RATING,
): DriverDTO {
  return {
    id: driver.id,
    name: driver.name,
    phone: driver.phone,
    vehicle_type: driver.vehicleType,
    plate_number: driver.plateNumber,
    photo_url: driverPhotoUrl(driver.photoKey),
    status: driver.status,
    is_online: driver.isOnline,
    last_seen_at: driver.lastSeenAt ? driver.lastSeenAt.toISOString() : null,
    created_at: driver.createdAt.toISOString(),
    rating: rating.rating,
    rating_count: rating.rating_count,
  };
}

/** Ringkasan untuk driver yang belum punya penilaian — dipakai sebagai nilai bawaan murni. */
export const EMPTY_DRIVER_RATING: DriverRatingSummaryDTO = { rating: null, rating_count: 0 };

export function toOrderRatingDTO(row: OrderRatingRow): OrderRatingDTO {
  return {
    order_id: row.orderId,
    stars: row.stars,
    comment: row.comment,
    created_at: row.createdAt.toISOString(),
  };
}

/**
 * Dokumen driver dengan alamat berkas yang sesuai **siapa yang membacanya**.
 *
 * Jalur pemilik (`/api/v1/driver/me/...`) selalu diartikan "dokumen saya", jadi staf tidak
 * boleh menerimanya walau hanya untuk ditautkan dari dashboard — ia diarahkan ke jalur staf
 * (`/api/v1/admin/drivers/{id}/documents/{kind}/file`), yang hak aksesnya diperiksa di sisi
 * staf, bukan di sisi driver.
 */
export function toDriverDocumentDTO(
  document: DriverDocumentRow,
  options: { asStaff?: boolean } = {},
): DriverDocumentDTO {
  // Berkas yang diunggah driver adalah **kunci objek**, dan kunci tidak bisa dibuka apa adanya.
  // Baris lama yang diisi staf berisi URL penuh, dan itu diteruskan apa adanya supaya data lama
  // tetap terbaca.
  const stored = isStoredObjectKey(document.fileUrl);

  return {
    id: document.id,
    kind: document.kind,
    file_url: !stored
      ? document.fileUrl
      : options.asStaff
        ? staffDriverDocumentFileUrl(document.driverId, document.kind)
        : driverDocumentFileUrl(document.kind),
    verified_at: document.verifiedAt ? document.verifiedAt.toISOString() : null,
    rejection_reason: document.rejectionReason,
  };
}

export interface CustomerDTO {
  id: string;
  name: string;
  email: string;
  phone: string;
  status: CustomerRow['status'];
  balance: number;
  created_at: string;
}

export interface CustomerDetailDTO extends CustomerDTO {
  total_orders: number;
  completed_orders: number;
  cancelled_orders: number;
  total_spend: number;
}

export function toCustomerDTO(customer: CustomerRow, balance: number): CustomerDTO {
  return {
    id: customer.id,
    name: customer.name,
    email: customer.email,
    phone: customer.phone,
    status: customer.status,
    balance,
    created_at: customer.createdAt.toISOString(),
  };
}

export interface StaffDTO {
  id: string;
  name: string;
  email: string;
  role: StaffRow['role'];
  status: StaffRow['status'];
  last_login_at: string | null;
}

export function toStaffDTO(staff: StaffRow): StaffDTO {
  return {
    id: staff.id,
    name: staff.name,
    email: staff.email,
    role: staff.role,
    status: staff.status,
    last_login_at: staff.lastLoginAt ? staff.lastLoginAt.toISOString() : null,
  };
}

export interface PaymentDTO {
  id: string;
  order_id: string;
  order_code: string | null;
  method: string;
  amount: number;
  status: PaymentRow['status'];
  provider_ref: string | null;
  refund_amount: number | null;
  refund_reason: string | null;
  refunded_at: string | null;
  paid_at: string | null;
  created_at: string;
}

export function toPaymentDTO(payment: PaymentRow, orderCode: string | null): PaymentDTO {
  return {
    id: payment.id,
    order_id: payment.orderId,
    order_code: orderCode,
    method: payment.method,
    amount: payment.amount,
    status: payment.status,
    provider_ref: payment.providerRef,
    refund_amount: payment.refundAmount,
    refund_reason: payment.refundReason,
    refunded_at: payment.refundedAt ? payment.refundedAt.toISOString() : null,
    paid_at: payment.paidAt ? payment.paidAt.toISOString() : null,
    created_at: payment.createdAt.toISOString(),
  };
}

export interface VoucherDTO {
  id: string;
  code: string;
  description: string;
  type: VoucherRow['type'];
  value: number;
  max_discount: number | null;
  min_fare: number;
  quota: number;
  used_count: number;
  starts_at: string;
  ends_at: string;
  is_active: boolean;
}

export function toVoucherDTO(voucher: VoucherRow): VoucherDTO {
  return {
    id: voucher.id,
    code: voucher.code,
    description: voucher.description,
    type: voucher.type,
    value: voucher.value,
    max_discount: voucher.maxDiscount,
    min_fare: voucher.minFare,
    quota: voucher.quota,
    used_count: voucher.usedCount,
    starts_at: voucher.startsAt.toISOString(),
    ends_at: voucher.endsAt.toISOString(),
    is_active: voucher.isActive,
  };
}

export interface WalletLedgerDTO {
  id: string;
  delta: number;
  reason: string;
  ref_order_id: string | null;
  balance_after: number;
  created_at: string;
}

export function toWalletLedgerDTO(entry: WalletLedgerRow): WalletLedgerDTO {
  return {
    id: entry.id,
    delta: entry.delta,
    reason: entry.reason,
    ref_order_id: entry.refOrderId,
    balance_after: entry.balanceAfter,
    created_at: entry.createdAt.toISOString(),
  };
}

export interface AuditLogDTO {
  id: string;
  staff_user_id: string | null;
  staff_name: string | null;
  action: string;
  entity_type: string;
  entity_id: string | null;
  before: Record<string, unknown> | null;
  after: Record<string, unknown> | null;
  ip: string | null;
  created_at: string;
}

export function toAuditLogDTO(log: AuditLogRow, staffName: string | null): AuditLogDTO {
  return {
    id: log.id,
    staff_user_id: log.staffUserId,
    staff_name: staffName,
    action: log.action,
    entity_type: log.entityType,
    entity_id: log.entityId,
    before: (log.before as Record<string, unknown> | null) ?? null,
    after: (log.after as Record<string, unknown> | null) ?? null,
    ip: log.ip,
    created_at: log.createdAt.toISOString(),
  };
}
