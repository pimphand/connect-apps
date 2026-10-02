import type { ChatMessageDTO, ChatSenderRole } from './chat';
import type { OrderStatus } from './orders';
import type { RouteLeg, RoutePoint, RouteProgress, RouteProvider } from './routes';
import type { SimulationRequestDTO, SimulationRequestRemovalReason } from './simulation';

/** Versi kontrak kanal realtime; klien menolak koneksi dengan versi yang tidak dikenal. */
export const CHANNEL_PROTOCOL_VERSION = 1;

/** Klien mengirim `{"type":"ping"}` setiap 30 detik agar koneksi tidak diputus edge Cloudflare. */
export const CHANNEL_HEARTBEAT_SECONDS = 30;

/**
 * Peran penyimak kanal. `staff` dipakai dashboard (mis. halaman simulasi) — staf boleh
 * menyimak order mana pun yang bisa ia lihat di dashboard, dan hanya bisa membaca
 * (kanal ini tidak punya perintah tulis).
 */
export type ChannelRole = 'customer' | 'driver' | 'staff';

/** Semua peran yang sah — dipakai validasi tiket dan pemetaan di klien. */
export const CHANNEL_ROLES: readonly ChannelRole[] = ['customer', 'driver', 'staff'] as const;

export function isChannelRole(value: unknown): value is ChannelRole {
  return typeof value === 'string' && (CHANNEL_ROLES as readonly string[]).includes(value);
}

/**
 * Ringkasan rute tanpa geometri. Geometri (bisa ratusan titik) hanya dikirim sekali
 * lewat `GET /orders/{id}/track`; event realtime cukup membawa identitas rute
 * (`computed_at`) supaya klien tahu kapan harus menggambar ulang.
 */
export interface ChannelRouteSummary {
  leg: RouteLeg;
  label: string;
  provider: RouteProvider;
  origin: RoutePoint;
  destination: RoutePoint;
  distance_meters: number;
  duration_seconds: number;
  computed_at: string;
  cached: boolean;
}

/** Dikirim sekali saat klien tersambung. */
export interface ChannelReadyEvent {
  type: 'ready';
  protocol_version: number;
  order_id: string;
  role: ChannelRole;
  heartbeat_seconds: number;
  at: string;
}

/** Status order berubah (accept, pengantaran mulai, selesai, dibatalkan, …). */
export interface ChannelOrderStatusEvent {
  type: 'order.status';
  order_id: string;
  status: OrderStatus;
  at: string;
}

/** Posisi driver baru + progres ikon motor setelah ditempelkan ke rute. */
export interface ChannelDriverLocationEvent {
  type: 'driver.location';
  order_id: string;
  status: OrderStatus;
  driver_location: { lat: number; lng: number; updated_at: string };
  route: ChannelRouteSummary | null;
  progress: RouteProgress | null;
  at: string;
}

/**
 * Pesan chat baru di kanal order (penumpang ↔ driver).
 *
 * Payloadnya memuat pesan lengkapnya — termasuk `sender_name` — supaya penerima tidak
 * perlu memanggil ulang daftar pesan untuk menampilkannya (aturan yang sama dengan event
 * feed). Yang menulis pesan tetap lewat `POST /orders/{id}/messages`; kanal ini hanya
 * membawa hasilnya (lihat docs/chat_api.md).
 */
export interface ChannelChatMessageEvent {
  type: 'chat.message';
  order_id: string;
  message: ChatMessageDTO;
  at: string;
}

/**
 * Pihak lawan sudah membaca pesan — dipakai pengirim untuk mengganti centang.
 *
 * Hanya satu event per pengambilan daftar (bukan satu per pesan): `last_read_message_id`
 * adalah pesan terbaru yang dibaca, jadi klien menandai semua pesannya sampai id itu.
 */
export interface ChannelChatReadEvent {
  type: 'chat.read';
  order_id: string;
  /** Peran yang membaca (bukan yang menerima). */
  reader: ChatSenderRole;
  last_read_message_id: string;
  read_at: string;
  at: string;
}

/* --------------------------------- kanal feed --------------------------------- */

/**
 * Kanal **feed** berbeda dari kanal order: ia tidak melekat pada satu perjalanan,
 * melainkan pada sebuah daftar. Dua feed yang ada:
 *
 * - `staff:requests` — permintaan penumpang tanpa driver. Dipakai halaman `/simulasi`
 *   supaya permintaan baru muncul tanpa memanggil daftar berkala.
 * - `driver:{id}:offers` — tawaran order di sekitar satu driver. Dipakai aplikasi driver
 *   supaya ia tahu ada order baru tanpa memanggil `/driver/orders/available` berkala.
 *
 * Keduanya satu DO per kunci, persis seperti kanal order satu DO per order.
 */
export const STAFF_REQUESTS_CHANNEL_KEY = 'staff:requests';

const DRIVER_OFFERS_PREFIX = 'driver:';
const DRIVER_OFFERS_SUFFIX = ':offers';

/** Kunci kanal tawaran milik satu driver. */
export function driverOffersChannelKey(driverId: string): string {
  return `${DRIVER_OFFERS_PREFIX}${driverId}${DRIVER_OFFERS_SUFFIX}`;
}

/** Permintaan penumpang baru yang bisa diambil staf. Membawa payload lengkapnya. */
export interface ChannelRequestAvailableEvent {
  type: 'request.available';
  request: SimulationRequestDTO;
  at: string;
}

/** Permintaan hilang dari daftar (diambil staf lain / dibatalkan / dapat driver). */
export interface ChannelRequestRemovedEvent {
  type: 'request.removed';
  request_id: string;
  reason: SimulationRequestRemovalReason;
  at: string;
}

/**
 * Isi kartu tawaran untuk aplikasi driver. Sengaja memuat seluruh yang dibutuhkan kartu
 * (rute, tarif, jarak) supaya penerima event tidak perlu memanggil API lagi — nomor telepon
 * penumpang tetap tidak ikut, sama seperti `DriverOfferDTO`.
 */
export interface ChannelOrderOffer {
  order_id: string;
  code: string;
  service_type: string;
  status: OrderStatus;
  pickup: { address: string; lat: number; lng: number };
  drop: { address: string; lat: number; lng: number };
  distance_meters: number;
  total: number;
  payment_method: string;
  customer_name: string;
  /** Jarak driver → titik jemput saat event dibuat; null kalau posisi driver belum ada. */
  distance_to_pickup_meters: number | null;
  created_at: string;
  /**
   * Batas akhir jendela tawaran (ISO, UTC). Klien memakainya untuk menghitung mundur dan
   * menghilangkan kartu tepat waktu walau event penghapusan terlambat/terlewat.
   * `null` pada siaran radius cadangan yang tidak punya jendela per driver.
   */
  expires_at: string | null;
}

/** Order baru di sekitar driver. */
export interface ChannelOrderOfferAvailableEvent {
  type: 'order.available';
  offer: ChannelOrderOffer;
  at: string;
}

/** Order di sekitar driver sudah tidak bisa diambil lagi. */
export interface ChannelOrderOfferRemovedEvent {
  type: 'order.removed';
  order_id: string;
  at: string;
}

/**
 * Server mematikan sendiri status Online driver ini.
 *
 * Satu-satunya sebabnya saat ini: saldo dompet di bawah batas setelah perjalanan selesai.
 * Angka saldonya ikut dikirim supaya aplikasi bisa langsung menjelaskan alasannya — bukan
 * hanya mengubah sakelar menjadi Offline tanpa keterangan. Tidak ada `order_id`: yang
 * berubah adalah keadaan driver, bukan satu order. Tipe barunya sengaja dipisah supaya klien
 * lama yang belum mengenalnya bisa mengabaikannya (lihat `parseDriverFeedEvent`).
 */
export interface ChannelDriverForcedOfflineEvent {
  type: 'driver.offline';
  reason: 'BALANCE_BELOW_MINIMUM';
  balance: number;
  min_balance: number;
  at: string;
}

/** Semua event yang hanya beredar di kanal feed. */
export type ChannelFeedEvent =
  | ChannelRequestAvailableEvent
  | ChannelRequestRemovedEvent
  | ChannelOrderOfferAvailableEvent
  | ChannelOrderOfferRemovedEvent
  | ChannelDriverForcedOfflineEvent;

/** Jawaban `{"type":"ping"}` dari klien. */
export interface ChannelPongEvent {
  type: 'pong';
  at: string;
}

/** Pesan klien tidak dikenal/di luar protokol v1. */
export interface ChannelErrorEvent {
  type: 'error';
  code: string;
  at: string;
}

export type ChannelEvent =
  | ChannelReadyEvent
  | ChannelOrderStatusEvent
  | ChannelDriverLocationEvent
  | ChannelChatMessageEvent
  | ChannelChatReadEvent
  | ChannelFeedEvent
  | ChannelPongEvent
  | ChannelErrorEvent;

/**
 * Event yang terikat ke satu order **perjalanan** — inilah yang disiarkan lewat
 * `publishOrderEvent()`; sisanya (ready/pong/error) hanya dikirim Durable Object ke
 * socket yang bersangkutan.
 *
 * Sengaja berupa daftar tipe, bukan `'order_id' in event`: event feed juga membawa
 * `order_id`, jadi pengecekan properti akan salah menebak.
 */
export type OrderChannelEvent =
  | ChannelOrderStatusEvent
  | ChannelDriverLocationEvent
  | ChannelChatMessageEvent
  | ChannelChatReadEvent;

export type ChannelEventType = ChannelEvent['type'];

/** Pesan dari klien ke server: hanya ping di protokol v1 (tidak ada perintah tulis). */
export interface ChannelClientMessage {
  type: 'ping';
}

export function isChannelClientMessage(value: unknown): value is ChannelClientMessage {
  return (
    typeof value === 'object' &&
    value !== null &&
    (value as { type?: unknown }).type === 'ping'
  );
}
