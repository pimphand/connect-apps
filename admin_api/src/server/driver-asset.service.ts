import { AppError, businessError } from '@/lib/http/errors';
import { detectImage, imageExtensionFor, type DetectedImage } from '@/lib/image';
import {
  DRIVER_DOCUMENT_MAX_BYTES,
  DRIVER_IMAGE_MAX_DIMENSION,
  DRIVER_PHOTO_MAX_BYTES,
  type DriverDocumentKind,
} from '@/types/drivers';

import {
  deleteImageObject,
  imagesBucket,
  publicImageBaseUrl,
  readImageObject,
} from './image-bucket.service';

/**
 * Foto profil dan dokumen driver di penyimpanan berkas server.
 *
 * Yang membedakan keduanya bukan tempatnya (satu bucket), melainkan **siapa yang boleh
 * membukanya**:
 *
 * - **Foto profil** boleh disajikan lewat alamat publik (`CHAT_IMAGE_PUBLIC_BASE_URL`, mis. CDN
 *   di depan volume ini) kalau dikonfigurasi — ia memang akan terlihat di layar penumpang
 *   begitu driver menerima order.
 * - **Dokumen** (KTP/SIM/STNK) tidak pernah lewat alamat publik, titik. Kalau ditaruh di sana,
 *   siapa pun yang pernah melihat tautannya bisa membuka identitas driver, dan tautan seperti
 *   itu tidak pernah kedaluwarsa. Karena itu berkasnya hanya keluar lewat Worker setelah hak
 *   aksesnya diperiksa.
 *
 * Kunci objek memuat id driver supaya satu akun bisa ditelusuri tanpa database, dan uuid supaya
 * unggahan pengganti tidak menimpa yang lama — yang lama dihapus eksplisit sesudahnya, bukan
 * ditimpa, sehingga tidak ada jendela waktu gambar rusak.
 */

export interface StoredDriverImage extends DetectedImage {
  key: string;
  bytes: number;
}

/**
 * Format dan dimensi dibaca dari kepala berkasnya sendiri, bukan dari `Content-Type` klien —
 * aturan yang sama dengan gambar chat, dan alasannya sama: yang dikirim klien tidak bisa
 * dipercaya (`lib/image.ts`).
 */
function assertDriverImage(input: {
  bytes: Uint8Array;
  maxBytes: number;
  tooLargeMessage: string;
}): DetectedImage {
  if (input.bytes.byteLength === 0) {
    throw businessError('EMPTY_IMAGE', 'Berkas gambar kosong.');
  }

  if (input.bytes.byteLength > input.maxBytes) {
    throw new AppError('PAYLOAD_TOO_LARGE', 413, input.tooLargeMessage, {
      max_bytes: input.maxBytes,
    });
  }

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
    detected.width > DRIVER_IMAGE_MAX_DIMENSION ||
    detected.height > DRIVER_IMAGE_MAX_DIMENSION
  ) {
    throw businessError(
      'IMAGE_DIMENSION_TOO_LARGE',
      `Ukuran gambar melebihi batas ${DRIVER_IMAGE_MAX_DIMENSION} piksel.`,
      { max_dimension: DRIVER_IMAGE_MAX_DIMENSION },
    );
  }

  return detected;
}

async function putImage(
  key: string,
  bytes: Uint8Array,
  mime: string,
  cacheControl: string,
): Promise<void> {
  const bucket = await imagesBucket();
  if (!bucket) {
    throw new AppError(
      'IMAGE_STORAGE_UNAVAILABLE',
      503,
      'Penyimpanan gambar sedang tidak tersedia.',
    );
  }

  await bucket.put(key, bytes, { httpMetadata: { contentType: mime, cacheControl } });
}

/**
 * Alamat foto profil.
 *
 * Kalau bucket punya alamat publik, kuncinya ada di URL sehingga isinya boleh dicache selamanya
 * — unggahan berikutnya memakai kunci baru, jadi tidak akan pernah basi.
 *
 * Tanpa alamat publik (keadaan dev), gambarnya lewat Worker dengan jalur yang **tetap**. Jalur
 * tetap itu justru sebabnya versi kuncinya ditempelkan di query: tanpa itu, peramban yang sudah
 * pernah memuat foto lama akan terus menampilkannya walau driver sudah menggantinya.
 */
export function driverPhotoUrl(key: string | null): string | null {
  if (!key) return null;

  const base = publicImageBaseUrl();
  if (base) return `${base}/${key}`;

  return `/api/v1/driver/me/photo?v=${encodeURIComponent(key.split('/').pop() ?? key)}`;
}

/**
 * Alamat berkas dokumen untuk **pemiliknya** — selalu lewat Worker, tidak pernah alamat publik
 * bucket.
 */
export function driverDocumentFileUrl(kind: DriverDocumentKind): string {
  return `/api/v1/driver/me/documents/${kind}/file`;
}

/**
 * Alamat berkas dokumen untuk **staf** — jalur lain, karena staf tidak memegang bearer token
 * driver dan tidak boleh bisa memakai jalur pemilik (yang selalu diartikan "dokumen saya").
 * Yang memutuskan boleh-tidaknya tetap pemeriksaan `driver:read` di handler-nya.
 */
export function staffDriverDocumentFileUrl(driverId: string, kind: DriverDocumentKind): string {
  return `/api/v1/admin/drivers/${driverId}/documents/${kind}/file`;
}

/**
 * Media type dari kunci objek.
 *
 * Kunci memuat ekstensi yang ditulis server saat menyimpan (`imageExtensionFor`), jadi tipe
 * berkasnya bisa dibaca dari nama tanpa kolom database tambahan. Nilai tak dikenal jatuh ke
 * JPEG karena itulah cabang "png/webp tidak cocok" di `imageExtensionFor`.
 */
export function imageMimeForKey(key: string): string {
  switch (key.split('.').pop()?.toLowerCase()) {
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    default:
      return 'image/jpeg';
  }
}

export async function storeDriverPhoto(input: {
  driverId: string;
  bytes: Uint8Array;
}): Promise<StoredDriverImage> {
  const detected = assertDriverImage({
    bytes: input.bytes,
    maxBytes: DRIVER_PHOTO_MAX_BYTES,
    tooLargeMessage: `Ukuran foto melebihi ${DRIVER_PHOTO_MAX_BYTES / (1024 * 1024)} MB.`,
  });

  const key = `driver/${input.driverId}/photo/${crypto.randomUUID()}.${imageExtensionFor(detected.mime)}`;

  // Boleh dicache lama hanya kalau kuncinya memang ada di URL yang dilihat klien; kalau
  // dilayani Worker lewat jalur tetap, cache panjang justru menahan foto lama.
  const cacheControl = publicImageBaseUrl()
    ? 'public, max-age=31536000, immutable'
    : 'private, max-age=0';

  await putImage(key, input.bytes, detected.mime, cacheControl);

  return { ...detected, key, bytes: input.bytes.byteLength };
}

export async function storeDriverDocument(input: {
  driverId: string;
  kind: DriverDocumentKind;
  bytes: Uint8Array;
}): Promise<StoredDriverImage> {
  const detected = assertDriverImage({
    bytes: input.bytes,
    maxBytes: DRIVER_DOCUMENT_MAX_BYTES,
    tooLargeMessage: `Ukuran dokumen melebihi ${DRIVER_DOCUMENT_MAX_BYTES / (1024 * 1024)} MB.`,
  });

  // Nama objek memuat jenisnya supaya isi bucket bisa ditelusuri mata tanpa database.
  const key = `driver/${input.driverId}/documents/${input.kind}/${crypto.randomUUID()}.${imageExtensionFor(detected.mime)}`;

  // Dokumen tidak pernah publik, jadi tidak pernah boleh dicache publik.
  await putImage(key, input.bytes, detected.mime, 'private, max-age=0');

  return { ...detected, key, bytes: input.bytes.byteLength };
}

/** Isi objek; `null` kalau kuncinya kosong, objeknya hilang, atau penyimpanan tidak siap. */
export async function readDriverAsset(key: string | null): Promise<{
  body: ReadableStream;
  size: number;
} | null> {
  if (!key) return null;
  return readImageObject(key);
}

/** Membuang objek yang barisnya sudah tidak merujuknya lagi. */
export async function discardDriverAsset(key: string | null): Promise<void> {
  if (!key) return;
  await deleteImageObject(key);
}

/**
 * Hanya kunci objek yang boleh disimpan di database.
 *
 * Baris lama (diisi staf lewat seed/dashboard) bisa berisi URL penuh, dan URL itu tetap harus
 * bisa dibaca — tetapi unggahan dari aplikasi selalu berupa kunci. Memisahkannya di satu tempat
 * ini mencegah URL penuh diperlakukan sebagai kunci (dan sebaliknya) di dalam handler.
 */
export function isStoredObjectKey(value: string): boolean {
  return value.startsWith('driver/');
}
