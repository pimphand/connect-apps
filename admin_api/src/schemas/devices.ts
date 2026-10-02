import { z } from 'zod';

/**
 * Bentuk permintaan pendaftaran perangkat untuk notifikasi push.
 *
 * Dipakai bersama driver dan penumpang: yang berbeda hanya siapa pemiliknya (diambil dari
 * token, bukan dari isian), sedangkan tokennya sama-sama **FCM registration token** — satu
 * pemasangan aplikasi, satu token.
 */

/**
 * Token FCM ±150–200 karakter. Batas atasnya longgar tetapi ada, supaya tidak ada yang
 * menumpuk ribuan karakter di kolom unik.
 */
export const deviceTokenSchema = z
  .string()
  .trim()
  .min(1, 'Token perangkat wajib diisi.')
  .max(4_096);

export const devicePlatformSchema = z.enum(['android', 'ios']);

export const deviceRegistrationSchema = z.object({
  token: deviceTokenSchema,
  platform: devicePlatformSchema,
});

/** Melupakan perangkat saat pengguna keluar: cukup tokennya. */
export const deviceRemovalSchema = z.object({
  token: deviceTokenSchema,
});
