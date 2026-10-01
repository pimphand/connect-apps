/**
 * Aset driver yang diunggah sendiri: foto profil dan dokumen.
 *
 * Batas ukurannya sengaja terpisah dari batas gambar chat. Gambar chat sudah dikompresi di klien
 * sebelum dikirim (±70% kualitas, sisi terpanjang dibatasi), sedangkan **dokumen** adalah foto
 * KTP/SIM/STNK apa adanya dari kamera — teks kecil di dalamnya harus tetap terbaca petugas
 * verifikasi, jadi dikompresi habis bukan pilihan. Karena itu batas dokumen lebih longgar.
 */

/** Jenis dokumen yang bisa diunggah. Harus sama dengan enum `driver_document_kind` di database. */
export const DRIVER_DOCUMENT_KINDS = ['ktp', 'sim', 'stnk'] as const;
export type DriverDocumentKind = (typeof DRIVER_DOCUMENT_KINDS)[number];

export function isDriverDocumentKind(value: unknown): value is DriverDocumentKind {
  return (
    typeof value === 'string' && (DRIVER_DOCUMENT_KINDS as readonly string[]).includes(value)
  );
}

/** Batas ukuran berkas yang diterima. */
export const DRIVER_PHOTO_MAX_BYTES = 5 * 1024 * 1024;
export const DRIVER_DOCUMENT_MAX_BYTES = 8 * 1024 * 1024;

/**
 * Batas dimensi kedua aset.
 *
 * Berbeda dari `CHAT_IMAGE_MAX_DIMENSION` (4096) yang membatasi *apa yang dikirim klien*,
 * batas ini berlaku untuk apa pun yang sampai ke server — termasuk unggahan langsung dari
 * kamera ponsel yang belum dikompresi.
 */
export const DRIVER_IMAGE_MAX_DIMENSION = 6000;
