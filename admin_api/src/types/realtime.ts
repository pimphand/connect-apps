import type { OrderStatus } from './orders';
import type { RouteLeg, RoutePoint, RouteProgress, RouteProvider } from './routes';

/** Versi kontrak kanal realtime; klien menolak koneksi dengan versi yang tidak dikenal. */
export const CHANNEL_PROTOCOL_VERSION = 1;

/** Klien mengirim `{"type":"ping"}` setiap 30 detik agar koneksi tidak diputus edge Cloudflare. */
export const CHANNEL_HEARTBEAT_SECONDS = 30;

export type ChannelRole = 'customer' | 'driver';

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
  | ChannelPongEvent
  | ChannelErrorEvent;

/**
 * Event yang terikat ke satu order (karena itu punya `order_id`) — inilah yang
 * disiarkan lewat `src/realtime/publish.ts`; sisanya (ready/pong/error) hanya
 * dikirim Durable Object ke socket yang bersangkutan.
 */
export type OrderChannelEvent = ChannelOrderStatusEvent | ChannelDriverLocationEvent;

export function isOrderChannelEvent(event: ChannelEvent): event is OrderChannelEvent {
  return 'order_id' in event;
}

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
