import { env } from '@/env';
import { businessError, AppError } from '@/lib/http/errors';
import {
  CHAT_IMAGE_MAX_DIMENSION,
  detectImage,
  imageExtensionFor,
  type DetectedImage,
} from '@/lib/image';
import type { ChatMessageImageDTO } from '@/types/chat';

import type { OrderMessageRow } from './dto';

/**
 * Penyimpanan gambar chat di R2 (lihat docs/chat_api.md).
 *
 * Kenapa R2 dan bukan database: gambar chat adalah data besar yang ditulis sekali lalu dibaca
 * berulang, dan R2 menyajikannya lewat CDN tanpa membebani Worker maupun koneksi database —
 * sedangkan Postgres (Supabase) akan ikut membengkak hanya karena lampiran percakapan.
 *
 * Binding `CHAT_IMAGES` diambil **dinamis**, sama seperti binding Durable Object di
 * `realtime/publish.ts`: modul ini ikut dirantai oleh kode yang juga dipakai di luar Worker
 * (skrip `db:seed`, unit test), dan di runtime Node `cloudflare:workers` tidak ada — import
 * statis akan mematahkan skrip itu.
 */

/** Binding Cloudflare yang dibutuhkan modul ini. */
export interface ChatImageRuntimeEnv {
  CHAT_IMAGES?: R2Bucket | undefined;
}

/** Bentuk minimal permukaan R2Bucket yang dipakai — cukup untuk put/get/delete. */
export interface ChatImageBucket {
  put(
    key: string,
    value: ArrayBuffer | Uint8Array,
    options?: { httpMetadata?: { contentType?: string; cacheControl?: string } },
  ): Promise<unknown>;
  get(key: string): Promise<{ body: ReadableStream; size: number } | null>;
  delete(key: string): Promise<void>;
}

let cached: ChatImageBucket | null | undefined;

async function imagesBucket(): Promise<ChatImageBucket | null> {
  if (cached !== undefined) return cached;

  try {
    const { env: cloudflareEnv } = await import('cloudflare:workers');
    cached = (cloudflareEnv as ChatImageRuntimeEnv).CHAT_IMAGES ?? null;
  } catch {
    cached = null;
  }

  return cached;
}

/**
 * Alamat publik bucket, kalau dikonfigurasi (`CHAT_IMAGE_PUBLIC_BASE_URL`).
 *
 * Kosong berarti gambar disajikan **lewat Worker** (`GET /orders/{id}/messages/{id}/image`).
 * Itu keadaan dev: `wrangler dev` menyimpan objek R2 secara lokal, sehingga alamat publik
 * bucket produksi tidak akan menemukan apa-apa. Produksi mengisi variabel ini, jadi penumpang
 * dan driver langsung dilayani CDN dan Worker-nya tidak ikut bekerja saat gambar dibuka.
 */
function publicBaseUrl(): string | null {
  const base = env.CHAT_IMAGE_PUBLIC_BASE_URL?.trim();
  return base ? base.replace(/\/+$/, '') : null;
}

/**
 * Bentuk URL-nya dipisah dari pembacaan env supaya dua cabangnya bisa diuji tanpa
 * mengubah environment — cabang mana yang terpakai menentukan apakah gambar dilayani CDN
 * atau lewat Worker, dan salah pilih di dev membuat semua gambar tampak rusak.
 */
export function chatImageUrlFor(
  base: string | null,
  input: { orderId: string; messageId: string; key: string },
): string {
  if (base) return `${base}/${input.key}`;

  return `/api/v1/orders/${input.orderId}/messages/${input.messageId}/image`;
}

/** URL gambar untuk dikirim ke klien — satu tempat yang tahu soal perbedaan dev/produksi itu. */
export function chatImageUrl(input: { orderId: string; messageId: string; key: string }): string {
  return chatImageUrlFor(publicBaseUrl(), input);
}

/** Gambar yang menempel pada satu baris pesan, atau null untuk pesan teks biasa. */
export function toChatImageDTO(row: OrderMessageRow): ChatMessageImageDTO | null {
  if (!row.imageKey) return null;

  return {
    url: chatImageUrl({ orderId: row.orderId, messageId: row.id, key: row.imageKey }),
    mime: row.imageMime ?? '',
    width: row.imageWidth ?? 0,
    height: row.imageHeight ?? 0,
    bytes: row.imageBytes ?? 0,
  };
}

export interface StoredChatImage extends DetectedImage {
  key: string;
  bytes: number;
}

/**
 * Memvalidasi byte gambar lalu menaruhnya di R2.
 *
 * Validasi **tidak** mempercayai `Content-Type` maupun nama berkas dari klien: format dan
 * dimensi dibaca dari kepala berkasnya sendiri (lihat `lib/image.ts`). Kalau bukan gambar yang
 * didukung — atau dimensinya di luar batas wajar foto chat — tidak ada yang ditulis ke bucket.
 */
export async function storeChatImage(input: {
  orderId: string;
  bytes: Uint8Array;
}): Promise<StoredChatImage> {
  const detected = detectImage(input.bytes);

  if (!detected) {
    throw businessError(
      'UNSUPPORTED_IMAGE',
      'Berkas itu bukan gambar WebP, JPEG, atau PNG yang bisa dibaca.',
    );
  }

  if (
    detected.width <= 0 ||
    detected.height <= 0 ||
    detected.width > CHAT_IMAGE_MAX_DIMENSION ||
    detected.height > CHAT_IMAGE_MAX_DIMENSION
  ) {
    throw businessError(
      'IMAGE_DIMENSION_TOO_LARGE',
      `Ukuran gambar melebihi batas ${CHAT_IMAGE_MAX_DIMENSION} piksel.`,
      { max_dimension: CHAT_IMAGE_MAX_DIMENSION },
    );
  }

  const bucket = await imagesBucket();
  if (!bucket) {
    throw new AppError(
      'IMAGE_STORAGE_UNAVAILABLE',
      503,
      'Penyimpanan gambar sedang tidak tersedia.',
    );
  }

  // Id acak (bukan id pesan) karena kuncinya dibuat **sebelum** barisnya ada: berkasnya
  // diunggah lebih dulu, baru dicatat. Urutan itu disengaja — baris tanpa berkas akan
  // menampilkan gelembung rusak ke penumpang, sedangkan berkas tanpa baris hanya menyisakan
  // satu objek yang tidak dirujuk siapa pun.
  const key = `chat/${input.orderId}/${crypto.randomUUID()}.${imageExtensionFor(detected.mime)}`;

  await bucket.put(key, input.bytes, {
    httpMetadata: {
      contentType: detected.mime,
      // Kunci objek tidak pernah dipakai ulang, jadi isinya boleh dicache selamanya.
      cacheControl: 'public, max-age=31536000, immutable',
    },
  });

  return { ...detected, key, bytes: input.bytes.byteLength };
}

/** Membaca kembali isi objek — dipakai endpoint gambar Worker (mode dev/fallback). */
export async function readChatImage(key: string): Promise<{
  body: ReadableStream;
  size: number;
} | null> {
  const bucket = await imagesBucket();
  if (!bucket) return null;

  return await bucket.get(key);
}

/** Menghapus objek yang barisnya gagal disimpan, supaya tidak menumpuk tanpa rujukan. */
export async function discardChatImage(key: string): Promise<void> {
  const bucket = await imagesBucket();

  try {
    await bucket?.delete(key);
  } catch {
    // Objek yatim lebih baik daripada kegagalan yang menutupi kegagalan aslinya.
  }
}
