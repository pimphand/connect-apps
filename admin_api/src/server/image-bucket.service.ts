import { env } from '@/env';

/**
 * Akses ke bucket gambar R2 — satu tempat, dipakai gambar chat **dan** aset driver
 * (foto profil, dokumen).
 *
 * Kenapa R2 dan bukan database: isinya data besar yang ditulis sekali lalu dibaca berulang, dan
 * R2 menyajikannya tanpa membebani Worker maupun koneksi database — sedangkan Postgres
 * (Supabase) akan ikut membengkak hanya karena lampiran.
 *
 * Satu bucket dipakai bersama, bukan bucket per fitur, karena yang berbeda bukan tempatnya
 * melainkan **kebijakan penyajiannya**: gambar chat dan foto profil boleh lewat alamat publik,
 * sedangkan dokumen driver (KTP/SIM/STNK) tidak pernah.
 *
 * Binding `CHAT_IMAGES` diambil **dinamis**, sama seperti binding Durable Object di
 * `realtime/publish.ts`: modul ini ikut dirantai oleh kode yang juga dipakai di luar Worker
 * (skrip `db:seed`, unit test), dan di runtime Node `cloudflare:workers` tidak ada — import
 * statis akan mematahkan skrip itu.
 */

/** Binding Cloudflare yang dibutuhkan modul ini. */
export interface ImageRuntimeEnv {
  CHAT_IMAGES?: R2Bucket | undefined;
}

/** Bentuk minimal permukaan R2Bucket yang dipakai — cukup untuk put/get/delete. */
export interface ImageBucket {
  put(
    key: string,
    value: ArrayBuffer | Uint8Array,
    options?: { httpMetadata?: { contentType?: string; cacheControl?: string } },
  ): Promise<unknown>;
  get(key: string): Promise<{ body: ReadableStream; size: number } | null>;
  delete(key: string): Promise<void>;
}

let cached: ImageBucket | null | undefined;

export async function imagesBucket(): Promise<ImageBucket | null> {
  if (cached !== undefined) return cached;

  try {
    const { env: cloudflareEnv } = await import('cloudflare:workers');
    cached = (cloudflareEnv as ImageRuntimeEnv).CHAT_IMAGES ?? null;
  } catch {
    cached = null;
  }

  return cached;
}

/**
 * Alamat publik bucket, kalau dikonfigurasi (`CHAT_IMAGE_PUBLIC_BASE_URL`).
 *
 * Kosong berarti gambar disajikan **lewat Worker**. Itu keadaan dev: `wrangler dev` menyimpan
 * objek R2 secara lokal, sehingga alamat publik bucket produksi tidak akan menemukan apa-apa.
 */
export function publicImageBaseUrl(): string | null {
  const base = env.CHAT_IMAGE_PUBLIC_BASE_URL?.trim();
  return base ? base.replace(/\/+$/, '') : null;
}

/**
 * Respons berkas dari R2, atau `null` kalau objeknya tidak ada / penyimpanan tidak siap.
 *
 * `Content-Type` ditulis eksplisit karena objek di R2 menyimpannya sebagai metadata, dan respons
 * tanpa tipe membuat peramban mengunduh berkasnya alih-alih menampilkannya.
 */
export async function readImageObject(
  key: string,
): Promise<{ body: ReadableStream; size: number } | null> {
  const bucket = await imagesBucket();
  if (!bucket) return null;

  return await bucket.get(key);
}

/** Menghapus objek lama yang sudah tidak dirujuk baris mana pun. */
export async function deleteImageObject(key: string): Promise<void> {
  const bucket = await imagesBucket();

  try {
    await bucket?.delete(key);
  } catch {
    // Objek yatim lebih baik daripada kegagalan yang menutupi kegagalan aslinya.
  }
}
