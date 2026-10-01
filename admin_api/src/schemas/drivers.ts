import { z } from 'zod';

import { ORDER_STATUSES } from '@/types/orders';

import { cursorQuerySchema, optionalQuery, queryOrDefault } from './orders';

export const driverListQuerySchema = cursorQuerySchema.extend({
  status: optionalQuery(z.enum(['pending', 'active', 'suspended'])),
  online: optionalQuery(z.enum(['true', 'false']).transform((value) => value === 'true')),
  search: optionalQuery(z.string().trim().min(2).max(60)),
});

export const driverDocumentDecisionSchema = z.object({
  kind: z.enum(['ktp', 'sim', 'stnk']),
  decision: z.enum(['approve', 'reject']),
  rejection_reason: z.string().trim().min(5).max(280).optional(),
});

export const driverStatusActionSchema = z.object({
  action: z.enum(['suspend', 'activate']),
  reason: z.string().trim().min(5, 'Alasan minimal 5 karakter.').max(280).optional(),
});

export const driverAvailabilitySchema = z.object({
  is_online: z.boolean(),
  lat: z.number().min(-90).max(90).optional(),
  lng: z.number().min(-180).max(180).optional(),
});

export const driverLocationSchema = z.object({
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
});

/**
 * Token perangkat untuk notifikasi push (butir #3 fase 2).
 *
 * `token` dibatasi panjangnya (token FCM ±150–200 karakter) supaya tidak ada yang menumpuk
 * ribuan karakter di kolom unik — batas atasnya longgar, tetapi ada.
 */
export const driverDeviceSchema = z.object({
  token: z.string().trim().min(1, 'Token perangkat wajib diisi.').max(4_096),
  platform: z.enum(['android', 'ios']),
});

/** Melupakan perangkat saat driver keluar: cukup tokennya. */
export const driverDeviceRemovalSchema = z.object({
  token: z.string().trim().min(1, 'Token perangkat wajib diisi.').max(4_096),
});

/**
 * Daftar order masuk untuk driver: radius pencarian dari posisi driver dan
 * pembatasan jumlah. Aplikasi v1 hanya melayani kendaraan motor, jadi server
 * juga memfilter service_type (lihat listAvailableOrdersForDriver).
 *
 * Semua parameter lewat [optionalQuery] karena dua masalah nyata:
 * - `z.coerce.number()` mengubah `''` menjadi `0`, jadi `?lat=&lng=` dulu diam-diam
 *   dibaca sebagai posisi **0,0** (Teluk Guinea) dan seluruh order tersaring keluar; dan
 * - `?radius_meters=` / `?limit=` kosong menjadi `0` sehingga ditolak `400`.
 * Kosong kini berarti "tidak dikirim": tanpa posisi, penyaringan radius dilewati;
 * limit kembali ke default-nya. `radius_meters` sendiri **tidak** lagi punya default di sini:
 * kosong = ikut pengaturan dashboard (`getOfferRadiusMeters`), supaya angka radius tidak
 * dipatok di klien dan perubahan pengaturan berlaku untuk semua klien.
 */
export const driverAvailableOrdersQuerySchema = z.object({
  lat: optionalQuery(z.coerce.number().min(-90).max(90)),
  lng: optionalQuery(z.coerce.number().min(-180).max(180)),
  radius_meters: optionalQuery(z.coerce.number().int().min(100).max(20_000)),
  limit: queryOrDefault(z.coerce.number().int().min(1).max(50).default(20)),
});

/** Riwayat + order aktif milik satu driver. */
export const driverOrderListQuerySchema = cursorQuerySchema.extend({
  status: optionalQuery(z.enum(ORDER_STATUSES)),
});

export type DriverAvailableOrdersQuery = z.infer<typeof driverAvailableOrdersQuerySchema>;

export type DriverListQuery = z.infer<typeof driverListQuerySchema>;
