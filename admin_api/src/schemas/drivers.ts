import { z } from 'zod';

import { DRIVER_OFFER_RADIUS_METERS, ORDER_STATUSES } from '@/types/orders';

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
 * Daftar order masuk untuk driver: radius pencarian dari posisi driver dan
 * pembatasan jumlah. Aplikasi v1 hanya melayani kendaraan motor, jadi server
 * juga memfilter service_type (lihat listAvailableOrdersForDriver).
 *
 * Semua parameter lewat [optionalQuery] karena dua masalah nyata:
 * - `z.coerce.number()` mengubah `''` menjadi `0`, jadi `?lat=&lng=` dulu diam-diam
 *   dibaca sebagai posisi **0,0** (Teluk Guinea) dan seluruh order tersaring keluar; dan
 * - `?radius_meters=` / `?limit=` kosong menjadi `0` sehingga ditolak `400`.
 * Kosong kini berarti "tidak dikirim": tanpa posisi, penyaringan radius dilewati;
 * radius & limit kembali ke default-nya.
 */
export const driverAvailableOrdersQuerySchema = z.object({
  lat: optionalQuery(z.coerce.number().min(-90).max(90)),
  lng: optionalQuery(z.coerce.number().min(-180).max(180)),
  radius_meters: queryOrDefault(
    z.coerce.number().int().min(100).max(20_000).default(DRIVER_OFFER_RADIUS_METERS),
  ),
  limit: queryOrDefault(z.coerce.number().int().min(1).max(50).default(20)),
});

/** Riwayat + order aktif milik satu driver. */
export const driverOrderListQuerySchema = cursorQuerySchema.extend({
  status: optionalQuery(z.enum(ORDER_STATUSES)),
});

export type DriverAvailableOrdersQuery = z.infer<typeof driverAvailableOrdersQuerySchema>;

export type DriverListQuery = z.infer<typeof driverListQuerySchema>;
