import { z } from 'zod';

import {
  DRIVER_OFFER_RADIUS_MAX_METERS,
  DRIVER_OFFER_RADIUS_MIN_METERS,
  DRIVER_OFFER_WINDOW_MAX_SECONDS,
  DRIVER_OFFER_WINDOW_MIN_SECONDS,
  SERVICE_TYPES,
} from '@/types/orders';

import { cursorQuerySchema, optionalQuery } from './orders';

export const auditLogQuerySchema = cursorQuerySchema.extend({
  action: optionalQuery(z.string().trim().min(3).max(60)),
  entity_type: optionalQuery(z.string().trim().min(3).max(40)),
});

export const fareConfigSchema = z.object({
  service_type: z.enum(SERVICE_TYPES),
  base_fare: z.coerce.number().int('Tarif dasar harus bilangan bulat rupiah.').min(0),
  per_km: z.coerce.number().int('Tarif per km harus bilangan bulat rupiah.').min(0),
  min_fare: z.coerce.number().int('Tarif minimum harus bilangan bulat rupiah.').min(0),
  platform_fee: z.coerce.number().int('Biaya platform harus bilangan bulat rupiah.').min(0),
  effective_from: z.coerce.date(),
});

/**
 * Form pengaturan radius tawaran. Diisi dalam **km** (satuan yang dibaca operator), disimpan
 * dalam **meter** (satuan yang dipakai seluruh API & perhitungan jarak).
 */
export const offerRadiusSchema = z.object({
  radius_km: z.coerce
    .number()
    .min(DRIVER_OFFER_RADIUS_MIN_METERS / 1000, 'Radius minimal 1 km.')
    .max(DRIVER_OFFER_RADIUS_MAX_METERS / 1000, 'Radius maksimal 20 km.')
    .transform((km) => Math.round(km * 1000)),
});

/**
 * Form pengaturan lama waktu driver menerima order (detik). Disimpan apa adanya — satuannya
 * sudah detik, sama dengan `offer_settings.offer_window_seconds`.
 */
export const offerWindowSchema = z.object({
  window_seconds: z.coerce
    .number()
    .int('Lama waktu harus bilangan bulat detik.')
    .min(DRIVER_OFFER_WINDOW_MIN_SECONDS, `Lama waktu minimal ${DRIVER_OFFER_WINDOW_MIN_SECONDS} detik.`)
    .max(DRIVER_OFFER_WINDOW_MAX_SECONDS, `Lama waktu maksimal ${DRIVER_OFFER_WINDOW_MAX_SECONDS} detik.`),
});

export type AuditLogQuery = z.infer<typeof auditLogQuerySchema>;
export type FareConfigBody = z.infer<typeof fareConfigSchema>;
export type OfferRadiusBody = z.infer<typeof offerRadiusSchema>;
export type OfferWindowBody = z.infer<typeof offerWindowSchema>;
