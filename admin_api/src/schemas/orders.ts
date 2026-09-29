import { z } from 'zod';

import { ORDER_STATUSES, PAYMENT_METHODS, SERVICE_TYPES } from '@/types/orders';
import { ROUTE_LEGS } from '@/types/routes';

const plainDateOrIso = z
  .string()
  .trim()
  .refine((value) => /^\d{4}-\d{2}-\d{2}$/.test(value) || !Number.isNaN(Date.parse(value)), {
    message: 'Format tanggal harus YYYY-MM-DD atau ISO 8601.',
  });

export const cursorQuerySchema = z.object({
  cursor: z.string().trim().min(1).optional(),
  limit: z.coerce.number().int().min(1).max(100).optional(),
});

export const orderListQuerySchema = cursorQuerySchema.extend({
  status: z.enum(ORDER_STATUSES).optional(),
  service: z.enum(SERVICE_TYPES).optional(),
  payment_method: z.enum(PAYMENT_METHODS).optional(),
  customer_id: z.string().uuid().optional(),
  driver_id: z.string().uuid().optional(),
  from: plainDateOrIso.optional(),
  to: plainDateOrIso.optional(),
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
  payment_method: z.enum(PAYMENT_METHODS),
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

/** Geometri rute hanya dikirim sekali; polling lanjutan memakai `include_route=false`. */
const includeRouteQuery = z
  .enum(['true', 'false'])
  .optional()
  .transform((value) => value !== 'false');

export const orderRouteQuerySchema = z.object({
  // Tanpa `leg`, leg ditentukan dari status order (lihat routeLegForStatus).
  leg: z.enum(ROUTE_LEGS).optional(),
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
