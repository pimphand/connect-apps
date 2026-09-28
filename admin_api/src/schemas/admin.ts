import { z } from 'zod';

import { SERVICE_TYPES } from '@/types/orders';

import { cursorQuerySchema } from './orders';

export const auditLogQuerySchema = cursorQuerySchema.extend({
  action: z.string().trim().min(3).max(60).optional(),
  entity_type: z.string().trim().min(3).max(40).optional(),
});

export const fareConfigSchema = z.object({
  service_type: z.enum(SERVICE_TYPES),
  base_fare: z.coerce.number().int('Tarif dasar harus bilangan bulat rupiah.').min(0),
  per_km: z.coerce.number().int('Tarif per km harus bilangan bulat rupiah.').min(0),
  min_fare: z.coerce.number().int('Tarif minimum harus bilangan bulat rupiah.').min(0),
  platform_fee: z.coerce.number().int('Biaya platform harus bilangan bulat rupiah.').min(0),
  effective_from: z.coerce.date(),
});

export type AuditLogQuery = z.infer<typeof auditLogQuerySchema>;
export type FareConfigBody = z.infer<typeof fareConfigSchema>;
