import { createReadStream } from 'node:fs';
import { mkdir, rm, stat, writeFile } from 'node:fs/promises';
import { dirname, resolve, sep } from 'node:path';
import { Readable } from 'node:stream';

import { env } from '@/env';

/**
 * Penyimpanan berkas gambar (chat + aset driver) di **disk lokal** — pengganti R2.
 *
 * Di VPS tidak ada object storage terkelola, jadi berkas ditulis ke `UPLOAD_DIR`
 * (bawaan `./uploads`, di container berupa volume `/app/data/uploads`). Yang disimpan
 * tetap **kunci objek** (`chat/<order>/<uuid>.jpg`, `driver/<id>/photo/...`), bukan URL:
 * bentuk URL tetap ditentukan `chat-image.service.ts` dan `driver-asset.service.ts`,
 * sama seperti sebelumnya.
 *
 * Catatan pemakaian: satu bucket dipakai bersama, bukan bucket per fitur, karena yang
 * berbeda bukan tempatnya melainkan **kebijakan penyajiannya** — gambar chat dan foto
 * profil boleh lewat alamat publik (kalau `CHAT_IMAGE_PUBLIC_BASE_URL` diisi),
 * sedangkan dokumen driver (KTP/SIM/STNK) tidak pernah.
 *
 * Kebijakan cache/`Content-Type` tidak disimpan di sini: responsnya sudah menentukannya
 * sendiri (gambar chat dari kolom `image_mime`, aset driver dari ekstensi kunci).
 */

/** Bentuk minimal bucket yang dipakai — cukup untuk put/get/delete. */
export interface ImageBucket {
  put(
    key: string,
    value: ArrayBuffer | Uint8Array,
    options?: { httpMetadata?: { contentType?: string; cacheControl?: string } },
  ): Promise<unknown>;
  get(key: string): Promise<{ body: ReadableStream; size: number } | null>;
  delete(key: string): Promise<void>;
}

/** Kunci objek yang boleh ditulis/dibaca: tanpa `..`, tanpa path absolut. */
const SAFE_KEY = /^[A-Za-z0-9][A-Za-z0-9._/-]*$/;

function uploadRoot(): string {
  return resolve(env.UPLOAD_DIR ?? './uploads');
}

/**
 * Menerjemahkan kunci objek menjadi path absolut di dalam `UPLOAD_DIR`, atau `null`
 * kalau kuncinya tidak aman (mis. `../../etc/passwd`).
 */
function resolveKey(root: string, key: string): string | null {
  if (!SAFE_KEY.test(key) || key.includes('..')) return null;

  const target = resolve(root, key);
  if (target !== root && !target.startsWith(root + sep)) return null;

  return target;
}

function createDiskBucket(root: string): ImageBucket {
  return {
    async put(key, value) {
      const target = resolveKey(root, key);
      if (!target) throw new Error('Kunci objek gambar tidak valid.');

      await mkdir(dirname(target), { recursive: true });
      const bytes = value instanceof Uint8Array ? value : new Uint8Array(value);
      await writeFile(target, bytes);
    },

    async get(key) {
      const target = resolveKey(root, key);
      if (!target) return null;

      const info = await stat(target).catch(() => null);
      if (!info?.isFile()) return null;

      // `Readable.toWeb` menjaga respons tetap streaming — gambar dokumen bisa beberapa MB,
      // dan isi berkas tidak perlu ditahan di memori sampai seluruhnya terbaca.
      const body = Readable.toWeb(createReadStream(target)) as unknown as ReadableStream;
      return { body, size: info.size };
    },

    async delete(key) {
      const target = resolveKey(root, key);
      if (!target) return;

      await rm(target, { force: true });
    },
  };
}

let cached: ImageBucket | null | undefined;

export async function imagesBucket(): Promise<ImageBucket | null> {
  if (cached !== undefined) return cached;

  try {
    const root = uploadRoot();
    await mkdir(root, { recursive: true });
    cached = createDiskBucket(root);
  } catch {
    // Direktori tidak bisa dibuat/ditulis: gambar berhenti dengan pesan jelas
    // (`IMAGE_STORAGE_UNAVAILABLE`), bukan mematahkan seluruh aplikasi.
    cached = null;
  }

  return cached;
}

/**
 * Alamat publik bucket, kalau dikonfigurasi (`CHAT_IMAGE_PUBLIC_BASE_URL`).
 *
 * Kosong berarti gambar disajikan lewat aplikasi (endpoint yang memeriksa hak akses).
 * Itu bawaan yang aman di VPS: berkasnya ada di disk server ini, bukan di CDN.
 */
export function publicImageBaseUrl(): string | null {
  const base = env.CHAT_IMAGE_PUBLIC_BASE_URL?.trim();
  return base ? base.replace(/\/+$/, '') : null;
}

/** Membaca kembali isi objek, atau `null` kalau berkasnya tidak ada. */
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
