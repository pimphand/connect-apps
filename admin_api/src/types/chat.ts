import type { OrderStatus } from './orders';

/**
 * Kontrak chat penumpang ↔ driver.
 *
 * Tinggal di `types/` (bukan di `server/chat.service.ts`) karena dipakai juga oleh kanal
 * realtime sebagai payload event — `realtime/` tidak boleh mengimpor lapisan server
 * (lihat catatan yang sama di `types/simulation.ts`).
 */

/** Panjang maksimal satu pesan. Divalidasi server, jadi klien boleh memakai angka yang sama. */
export const CHAT_MESSAGE_MAX_LENGTH = 500;

/** Pihak yang boleh mengirim pesan. Staf tidak punya kotak masuk chat (lihat docs/chat_api.md). */
export const CHAT_SENDER_ROLES = ['customer', 'driver'] as const;
export type ChatSenderRole = (typeof CHAT_SENDER_ROLES)[number];

export function isChatSenderRole(value: unknown): value is ChatSenderRole {
  return typeof value === 'string' && (CHAT_SENDER_ROLES as readonly string[]).includes(value);
}

/**
 * Status order yang masih boleh dikirimi pesan **baru**.
 *
 * `completed` dan `cancelled` sengaja tidak ikut: percakapan ditutup begitu perjalanan
 * berakhir. Riwayatnya tetap bisa dibaca kapan pun (hanya menulis yang ditutup), karena
 * kasus \"barang tertinggal\" hampir selalu diselesaikan lewat dukungan, bukan chat ulang.
 */
export const CHAT_WRITABLE_STATUSES: readonly OrderStatus[] = [
  'pending',
  'searching_driver',
  'driver_assigned',
  'driver_arriving',
  'driver_arrived',
  'trip_started',
];

export function chatIsWritable(status: OrderStatus): boolean {
  return CHAT_WRITABLE_STATUSES.includes(status);
}

/**
 * Satu pesan di percakapan sebuah order.
 *
 * `sender_role` sengaja dikirim eksplisit supaya klien tidak perlu menebak \"ini pesan
 * saya atau bukan\" dari membandingkan id (kedua aplikasi memakai realm token yang
 * berbeda, jadi id penumpang dan id driver tidak bisa dibandingkan silang).
 */
export interface ChatMessageDTO {
  id: string;
  order_id: string;
  sender_role: ChatSenderRole;
  /** id baris `users` (penumpang) atau `drivers` (driver) — lihat order_events sebagai preseden. */
  sender_id: string;
  sender_name: string;
  body: string;
  /** Diisi saat pihak lawan mengambil daftar pesan; null = belum dibaca. */
  read_at: string | null;
  created_at: string;
}
