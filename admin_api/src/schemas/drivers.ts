import { z } from 'zod';

import { ORDER_STATUSES } from '@/types/orders';

import { cursorQuerySchema } from './orders';

export const driverListQuerySchema = cursorQuerySchema.extend({
  status: z.enum(['pending', 'active', 'suspended']).optional(),
  online: z
    .enum(['true', 'false'])
    .transform((value) => value === 'true')
    .optional(),
  search: z.string().trim().min(2).max(60).optional(),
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
 */
export const driverAvailableOrdersQuerySchema = z.object({
  lat: z.coerce.number().min(-90).max(90).optional(),
  lng: z.coerce.number().min(-180).max(180).optional(),
  radius_meters: z.coerce.number().int().min(100).max(20_000).default(5_000),
  limit: z.coerce.number().int().min(1).max(50).default(20),
});

/** Riwayat + order aktif milik satu driver. */
export const driverOrderListQuerySchema = cursorQuerySchema.extend({
  status: z.enum(ORDER_STATUSES).optional(),
});

export type DriverAvailableOrdersQuery = z.infer<typeof driverAvailableOrdersQuerySchema>;

export type DriverListQuery = z.infer<typeof driverListQuerySchema>;
