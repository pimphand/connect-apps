import { z } from 'zod';

import {
  BOOKING_PAYMENT_METHODS,
  ORDER_STATUSES,
  PAYMENT_METHODS,
  SERVICE_TYPES,
} from '@/types/orders';
import { ROUTE_LEGS } from '@/types/routes';

const plainDateOrIso = z
  .string()
  .trim()
  .refine((value) => /^\d{4}-\d{2}-\d{2}$/.test(value) || !Number.isNaN(Date.parse(value)), {
    message: 'Format tanggal harus YYYY-MM-DD atau ISO 8601.',
  });

/**
 * Query string dari form filter dashboard selalu memuat **semua** field, termasuk
 * yang tidak dipakai: `?status=searching_driver&service=&payment_method=&from=`.
 * Bagi zod, string kosong bukan "tidak ada" — `z.enum(...).optional()` menolak `''`
 * sehingga setiap kali tombol "Terapkan filter" ditekan dengan sebagian filter
 * kosong, halaman membalas "Filter yang dikirim tidak valid".
 *
 * Helper ini menjembatani keduanya: string kosong (atau berisi spasi saja) dianggap
 * tidak dikirim. Dipakai semua schema query daftar, bukan hanya order.
 */
export function optionalQuery<T extends z.ZodTypeAny>(schema: T) {
  return z.preprocess(normalizeQuery, schema.optional());
}

/**
 * Sama seperti [optionalQuery], tetapi untuk schema yang **sudah** menerima
 * `undefined` karena punya `.default()` (mis. `limit`).
 *
 * Membungkus schema seperti itu dengan `.optional()` justru membatalkan default-nya
 * (ZodOptional mem-`short-circuit` sebelum default dijalankan) sehingga nilainya
 * menjadi `undefined` — bukan `5_000`.
 */
export function queryOrDefault<T extends z.ZodTypeAny>(schema: T) {
  return z.preprocess(normalizeQuery, schema);
}

/** `''` (atau spasi saja) berarti parameter tidak dikirim, bukan nilai kosong. */
function normalizeQuery(value: unknown): unknown {
  return typeof value === 'string' && value.trim() === '' ? undefined : value;
}


export const cursorQuerySchema = z.object({
  cursor: optionalQuery(z.string().trim().min(1)),
  limit: optionalQuery(z.coerce.number().int().min(1).max(100)),
});

export const orderListQuerySchema = cursorQuerySchema.extend({
  status: optionalQuery(z.enum(ORDER_STATUSES)),
  service: optionalQuery(z.enum(SERVICE_TYPES)),
  payment_method: optionalQuery(z.enum(PAYMENT_METHODS)),
  customer_id: optionalQuery(z.string().uuid()),
  driver_id: optionalQuery(z.string().uuid()),
  from: optionalQuery(plainDateOrIso),
  to: optionalQuery(plainDateOrIso),
});

export const coordinateSchema = z.object({
  address: z.string().trim().min(3, 'Alamat minimal 3 karakter.').max(300),
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
});

export const createOrderSchema = z.object({
  service_type: z.enum(SERVICE_TYPES),
  pickup: coordinateSchema,
  drop: coordinateSchema,
  // Penumpang hanya boleh memilih dua cara bayar yang ditawarkan; `midtrans` ditetapkan
  // server saat pembayarannya benar-benar masuk lewat gateway.
  payment_method: z.enum(BOOKING_PAYMENT_METHODS),
  voucher_code: z.string().trim().min(3).max(32).optional(),
});

export const fareEstimateSchema = z.object({
  service_type: z.enum(SERVICE_TYPES),
  pickup: coordinateSchema.pick({ lat: true, lng: true }),
  drop: coordinateSchema.pick({ lat: true, lng: true }),
  voucher_code: z.string().trim().min(3).max(32).optional(),
});

export const cancelOrderSchema = z.object({
  reason: z
    .string()
    .trim()
    .min(5, 'Alasan pembatalan minimal 5 karakter.')
    .max(280, 'Alasan pembatalan maksimal 280 karakter.'),
});

/** Penilaian penumpang (`POST /api/v1/orders/{id}/rating`). Komentar opsional; kosong = tidak ada. */
export const orderRatingSchema = z.object({
  stars: z
    .number({ invalid_type_error: 'Nilai bintang harus berupa angka.' })
    .int('Nilai bintang harus bilangan bulat.')
    .min(1, 'Minimal 1 bintang.')
    .max(5, 'Maksimal 5 bintang.'),
  comment: z
    .string()
    .trim()
    .max(280, 'Komentar maksimal 280 karakter.')
    .optional()
    .transform((value) => (value && value.length > 0 ? value : undefined)),
});

export const assignOrderSchema = z.object({
  driver_id: z.string().uuid('Pilih driver terlebih dahulu.'),
});

export const orderNoteSchema = z.object({
  body: z
    .string()
    .trim()
    .min(3, 'Catatan minimal 3 karakter.')
    .max(1000, 'Catatan maksimal 1000 karakter.'),
});

/** Geometri rute hanya dikirim sekali; snapshot lanjutan memakai `include_route=false`. */
/**
 * `include_route` bawaan **true** (kirim geometri).
 *
 * Nilai kosong (`?include_route=`) diperlakukan sama seperti tidak dikirim — sebagian
 * klien HTTP tetap menuliskan key tanpa nilai untuk parameter opsional, dan itu tidak
 * boleh berakhir `400`. Karena itu `''` dinormalisasi **sebelum** schema dijalankan,
 * bukan dengan membungkus `.optional()` di luar rantai transform (ZodOptional
 * mem-`short-circuit` sehingga transform-nya tidak jalan dan nilainya jadi `undefined`).
 */
const includeRouteQuery = z.preprocess(
  normalizeQuery,
  z
    .enum(['true', 'false'])
    .optional()
    .transform((value) => value !== 'false'),
);

export const orderRouteQuerySchema = z.object({
  // Tanpa `leg`, leg ditentukan dari status order (lihat routeLegForStatus).
  leg: optionalQuery(z.enum(ROUTE_LEGS)),
  include_route: includeRouteQuery,
});

export const orderTrackQuerySchema = z.object({
  include_route: includeRouteQuery,
});

export const orderIdParamSchema = z.object({
  id: z.string().uuid('ID order tidak valid.'),
});

export type OrderListQuery = z.infer<typeof orderListQuerySchema>;
export type CreateOrderBody = z.infer<typeof createOrderSchema>;
export type FareEstimateBody = z.infer<typeof fareEstimateSchema>;
export type OrderRatingBody = z.infer<typeof orderRatingSchema>;
