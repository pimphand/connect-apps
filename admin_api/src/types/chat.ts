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

/**
 * Ukuran maksimal satu gambar chat.
 *
 * Angka ini longgar dengan sengaja: klien sudah mengompres ke WebP ±70% sebelum mengunggah
 * (foto 12 MP biasanya jadi 100–300 KB), jadi 5 MB hanya menangkap klien yang salah atau
 * berkas yang disusun tangan — bukan membatasi gambar sungguhan.
 */
export const CHAT_IMAGE_MAX_BYTES = 5 * 1024 * 1024;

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
/**
 * Gambar yang menempel pada satu pesan.
 *
 * `url` sudah siap pakai: server yang menentukan apakah ia menunjuk ke bucket publik R2
 * (produksi) atau ke endpoint gambar Worker (dev, di mana objeknya belum ada di R2 nyata).
 * Klien tidak perlu tahu bedanya — lihat `chatImageUrl` di `server/chat-image.service.ts`.
 */
export interface ChatMessageImageDTO {
  url: string;
  mime: string;
  /** Dimensi sebenarnya, dibaca server dari header berkas — bukan dari klaim klien. */
  width: number;
  height: number;
  bytes: number;
}

export interface ChatMessageDTO {
  id: string;
  order_id: string;
  sender_role: ChatSenderRole;
  /** id baris `users` (penumpang) atau `drivers` (driver) — lihat order_events sebagai preseden. */
  sender_id: string;
  sender_name: string;
  /**
   * Isi teks. Untuk pesan gambar, boleh string kosong.
   *
   * Tetap wajib ada supaya klien tidak perlu membedakan "pesan teks" dan "pesan gambar"
   * sebagai dua bentuk data yang berbeda: satu di antaranya saja yang terisi.
   */
  body: string;
  /** Diisi hanya pada pesan gambar; null untuk pesan teks biasa. */
  image: ChatMessageImageDTO | null;
  /** Diisi saat pihak lawan mengambil daftar pesan; null = belum dibaca. */
  read_at: string | null;
  created_at: string;
}
