/**
 * Kepala gambar yang disusun tangan untuk pengujian.
 *
 * Kenapa tidak memakai berkas hasil encoder sungguhan: yang diuji adalah **offset byte**
 * kepala berkas, dan kepala yang dibuat manual bisa menentukan dengan pasti apakah offset
 * yang dipakai benar (mis. `VP8 ` meletakkan lebar di byte 26, bukan 24). Fixture hasil
 * encoder asli akan tetap lulus walau offset-nya salah baca — karena datanya kebetulan
 * cocok di dua tempat sekaligus.
 *
 * Modul ini sengaja **bukan** `*.test.ts` supaya tidak dikumpulkan sebagai berkas uji.
 */

export function writeAscii(bytes: Uint8Array, offset: number, text: string): void {
  for (let i = 0; i < text.length; i += 1) bytes[offset + i] = text.charCodeAt(i);
}

/** WebP lossy (`VP8 `): lebar & tinggi 14 bit di byte 26–29. */
export function webpLossy(width: number, height: number): Uint8Array {
  const bytes = new Uint8Array(32);
  writeAscii(bytes, 0, 'RIFF');
  writeAscii(bytes, 8, 'WEBP');
  writeAscii(bytes, 12, 'VP8 ');
  // frame tag (3 byte) + start code (3 byte), baru dimensinya.
  bytes[23] = 0x9d;
  bytes[24] = 0x01;
  bytes[25] = 0x2a;
  bytes[26] = width & 0xff;
  bytes[27] = (width >> 8) & 0x3f;
  bytes[28] = height & 0xff;
  bytes[29] = (height >> 8) & 0x3f;

  return bytes;
}

/** WebP lossless (`VP8L`): lebar−1 dan tinggi−1 dipadatkan dalam satu kata little-endian. */
export function webpLossless(width: number, height: number): Uint8Array {
  const bytes = new Uint8Array(32);
  writeAscii(bytes, 0, 'RIFF');
  writeAscii(bytes, 8, 'WEBP');
  writeAscii(bytes, 12, 'VP8L');
  bytes[20] = 0x2f;

  const bits = ((width - 1) & 0x3fff) | (((height - 1) & 0x3fff) << 14);
  bytes[21] = bits & 0xff;
  bytes[22] = (bits >>> 8) & 0xff;
  bytes[23] = (bits >>> 16) & 0xff;
  bytes[24] = (bits >>> 24) & 0xff;

  return bytes;
}

/** WebP extended (`VP8X`): dimensi kanvas 24 bit — bentuk yang membawa alpha/animasi. */
export function webpExtended(width: number, height: number): Uint8Array {
  const bytes = new Uint8Array(32);
  writeAscii(bytes, 0, 'RIFF');
  writeAscii(bytes, 8, 'WEBP');
  writeAscii(bytes, 12, 'VP8X');
  bytes[20] = 0x10; // flag alpha

  const w = width - 1;
  const h = height - 1;
  bytes[24] = w & 0xff;
  bytes[25] = (w >>> 8) & 0xff;
  bytes[26] = (w >>> 16) & 0xff;
  bytes[27] = h & 0xff;
  bytes[28] = (h >>> 8) & 0xff;
  bytes[29] = (h >>> 16) & 0xff;

  return bytes;
}

export function png(width: number, height: number): Uint8Array {
  const bytes = new Uint8Array(33);
  bytes.set([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 0);
  writeAscii(bytes, 12, 'IHDR');
  bytes[16] = (width >>> 24) & 0xff;
  bytes[17] = (width >>> 16) & 0xff;
  bytes[18] = (width >>> 8) & 0xff;
  bytes[19] = width & 0xff;
  bytes[20] = (height >>> 24) & 0xff;
  bytes[21] = (height >>> 16) & 0xff;
  bytes[22] = (height >>> 8) & 0xff;
  bytes[23] = height & 0xff;

  return bytes;
}

/**
 * JPEG dengan satu segmen APP0 sebelum SOF0.
 *
 * Segmen di tengah itu bukan pemanis: hanya dengan begitu terbukti pembacanya benar-benar
 * melompati badan segmen memakai panjangnya, bukan berjalan byte demi byte sampai kebetulan
 * menemukan sesuatu yang mirip SOF.
 */
export function jpeg(width: number, height: number): Uint8Array {
  const bytes = new Uint8Array(40);
  let i = 0;
  bytes[i++] = 0xff;
  bytes[i++] = 0xd8; // SOI

  bytes[i++] = 0xff;
  bytes[i++] = 0xe0; // APP0
  bytes[i++] = 0x00;
  bytes[i++] = 0x06; // panjang segmen 6 (termasuk dua byte ini)
  bytes[i++] = 0x4a;
  bytes[i++] = 0x46;
  bytes[i++] = 0x49;
  bytes[i++] = 0x46;

  bytes[i++] = 0xff;
  bytes[i++] = 0xc0; // SOF0
  bytes[i++] = 0x00;
  bytes[i++] = 0x11; // panjang 17
  bytes[i++] = 0x08; // presisi 8 bit
  bytes[i++] = (height >> 8) & 0xff;
  bytes[i++] = height & 0xff;
  bytes[i++] = (width >> 8) & 0xff;
  bytes[i] = width & 0xff;

  return bytes;
}
