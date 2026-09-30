/**
 * Pengenalan gambar dari byte-nya sendiri.
 *
 * Kenapa server perlu ini kalau klien sudah mengompres: format dan ukuran adalah satu-satunya
 * janji klien yang **tidak bisa** dipercaya. `Content-Type` yang dikirim klien (atau ekstensi
 * namanya) bisa saja berbohong, dan berkas 50 MB bisa menyamar sebagai gambar 1 KB. Dengan
 * membaca kepala berkasnya, server tahu pasti apa yang disimpannya — tanpa perlu men-decode
 * pikselnya, sehingga biayanya mikrodetik, bukan ratusan milidetik.
 *
 * Dimensi ikut dibaca dari header karena memang ada di sana: layar chat memakainya untuk
 * menyiapkan ruang sebelum gambarnya selesai diunduh, jadi gelembung tidak melompat.
 */

/**
 * Format yang diterima.
 *
 * WebP adalah format utama (hasil kompresi klien, ±70% kualitas). JPEG dan PNG hanya jalur
 * cadangan: perangkat yang encoder WebP-nya bermasalah tetap harus bisa mengirim gambar
 * daripada gagal tanpa jalan keluar — lihat catatan fallback di aplikasi penumpang.
 */
export const CHAT_IMAGE_MIME_TYPES = ['image/webp', 'image/jpeg', 'image/png'] as const;
export type ChatImageMimeType = (typeof CHAT_IMAGE_MIME_TYPES)[number];

/** Batas dimensi yang masuk akal untuk gambar chat; lebih dari ini berarti bukan foto chat. */
export const CHAT_IMAGE_MAX_DIMENSION = 4096;

export interface DetectedImage {
  mime: ChatImageMimeType;
  width: number;
  height: number;
}

/** Ekstensi untuk nama objek di R2 — dipakai agar berkasnya bisa dibuka langsung dari bucket. */
export function imageExtensionFor(mime: ChatImageMimeType): string {
  switch (mime) {
    case 'image/webp':
      return 'webp';
    case 'image/png':
      return 'png';
    default:
      return 'jpg';
  }
}

function ascii(bytes: Uint8Array, offset: number, length: number): string {
  let out = '';
  for (let i = offset; i < offset + length; i += 1) out += String.fromCharCode(bytes[i] as number);
  return out;
}

function u16be(bytes: Uint8Array, offset: number): number {
  return ((bytes[offset] as number) << 8) | (bytes[offset + 1] as number);
}

function u32be(bytes: Uint8Array, offset: number): number {
  return (
    (((bytes[offset] as number) << 24) |
      ((bytes[offset + 1] as number) << 16) |
      ((bytes[offset + 2] as number) << 8) |
      (bytes[offset + 3] as number)) >>>
    0
  );
}

function u16le(bytes: Uint8Array, offset: number): number {
  return (bytes[offset] as number) | ((bytes[offset + 1] as number) << 8);
}

function u24le(bytes: Uint8Array, offset: number): number {
  return (
    (bytes[offset] as number) |
    ((bytes[offset + 1] as number) << 8) |
    ((bytes[offset + 2] as number) << 16)
  );
}

function u32le(bytes: Uint8Array, offset: number): number {
  return (
    ((bytes[offset] as number) |
      ((bytes[offset + 1] as number) << 8) |
      ((bytes[offset + 2] as number) << 16) |
      ((bytes[offset + 3] as number) << 24)) >>>
    0
  );
}

/**
 * PNG: tanda tangan 8 byte, lalu chunk IHDR yang wajib paling depan — lebarnya
 * big-endian di offset 16, tingginya di 20.
 */
function detectPng(bytes: Uint8Array): DetectedImage | null {
  if (bytes.length < 24) return null;
  if (u32be(bytes, 0) !== 0x89504e47) return null;
  if (ascii(bytes, 12, 4) !== 'IHDR') return null;

  return { mime: 'image/png', width: u32be(bytes, 16), height: u32be(bytes, 20) };
}

/** Penanda awal scan yang membawa dimensi (SOF0–SOF15, kecuali DHT/JPG/DAC). */
function isJpegStartOfFrame(marker: number): boolean {
  return (
    (marker >= 0xc0 && marker <= 0xc3) ||
    (marker >= 0xc5 && marker <= 0xc7) ||
    (marker >= 0xc9 && marker <= 0xcb) ||
    (marker >= 0xcd && marker <= 0xcf)
  );
}

/**
 * JPEG: berjalan dari penanda ke penanda, melompati isi tiap segmen memakai panjangnya,
 * sampai ketemu SOF yang memuat tinggi (offset +5) dan lebar (offset +7).
 *
 * Ada tiga penanda tanpa badan yang harus dilewati satu-satu (SOI, EOI, dan RST0–RST7);
 * kalau tidak, panjang segmennya akan dibaca dari byte acak dan pencariannya salah jalur.
 */
function detectJpeg(bytes: Uint8Array): DetectedImage | null {
  if (bytes.length < 4) return null;
  if ((bytes[0] as number) !== 0xff || (bytes[1] as number) !== 0xd8) return null;

  let i = 2;
  while (i + 9 < bytes.length) {
    if ((bytes[i] as number) !== 0xff) {
      i += 1;
      continue;
    }

    const marker = bytes[i + 1] as number;

    // Byte pengisi di antara segmen.
    if (marker === 0xff) {
      i += 1;
      continue;
    }

    if (isJpegStartOfFrame(marker)) {
      return {
        mime: 'image/jpeg',
        height: u16be(bytes, i + 5),
        width: u16be(bytes, i + 7),
      };
    }

    if (marker === 0xd8 || marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
      i += 2;
      continue;
    }

    i += 2 + u16be(bytes, i + 2);
  }

  return null;
}

/**
 * WebP: kontainer RIFF dengan tiga bentuk payload yang mungkin.
 *
 * - `VP8 ` (lossy): dimensi 14 bit di dua pasang byte setelah start code.
 * - `VP8L` (lossless): dimensi dipadatkan jadi 14 bit masing-masing dalam satu kata little-endian.
 * - `VP8X` (extended, dipakai bila ada alpha/animasi): dimensi kanvas 24 bit.
 *
 * Klien boleh menghasilkan ketiganya — `Bitmap.compress` di Android bisa menulis VP8 atau VP8L
 * tergantung sumbernya — jadi ketiganya harus dikenali, bukan hanya bentuk yang paling umum.
 */
function detectWebp(bytes: Uint8Array): DetectedImage | null {
  // Cukup untuk kepala RIFF + empat huruf jenis payload.
  if (bytes.length < 20) return null;
  if (ascii(bytes, 0, 4) !== 'RIFF' || ascii(bytes, 8, 4) !== 'WEBP') return null;

  switch (ascii(bytes, 12, 4)) {
    case 'VP8 ':
      // Dimensi ada di byte 26–29, jadi 30 byte adalah syarat mutlaknya.
      if (bytes.length < 30) return null;

      return {
        mime: 'image/webp',
        width: u16le(bytes, 26) & 0x3fff,
        height: u16le(bytes, 28) & 0x3fff,
      };

    case 'VP8L': {
      // Bentuk paling ringkas: 20 byte kepala + 5 byte payload.
      if (bytes.length < 25) return null;

      const bits = u32le(bytes, 21);
      return {
        mime: 'image/webp',
        width: (bits & 0x3fff) + 1,
        height: ((bits >> 14) & 0x3fff) + 1,
      };
    }

    case 'VP8X':
      if (bytes.length < 30) return null;

      return {
        mime: 'image/webp',
        width: u24le(bytes, 24) + 1,
        height: u24le(bytes, 27) + 1,
      };

    default:
      return null;
  }
}

/**
 * Format + dimensi sebuah gambar, atau `null` kalau byte-nya bukan gambar yang didukung.
 * Urutan pemeriksaannya dari tanda tangan terpanjang ke terpendek supaya tidak ada
 * format yang tertutup oleh format lain.
 */
export function detectImage(bytes: Uint8Array): DetectedImage | null {
  const png = detectPng(bytes);
  if (png) return png;

  const webp = detectWebp(bytes);
  if (webp) return webp;

  return detectJpeg(bytes);
}
