import { z } from 'zod';

import { PAYMENT_METHODS, SERVICE_TYPES } from '@/types/orders';

import { coordinateSchema } from './orders';

/**
 * Skema halaman `/simulasi`.
 *
 * Koordinat divalidasi rentangnya (bukan `z.coerce`) supaya kesalahan ketik di form
 * langsung terlihat sebagai `VALIDATION_ERROR`, bukan berakhir sebagai titik di laut.
 */
export const simulationCreateSchema = z.object({
  customer_id: z.string().uuid('Pilih penumpang terlebih dahulu.'),
  service_type: z.enum(SERVICE_TYPES),
  pickup: coordinateSchema,
  drop: coordinateSchema,
  payment_method: z.enum(PAYMENT_METHODS),
  voucher_code: z.string().trim().min(3).max(32).optional(),
});

const positionSchema = z.object({
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
});

/**
 * Aksi simulasi dalam satu endpoint: satu berkas rute, satu tempat izin diperiksa, dan
 * `discriminatedUnion` memastikan setiap aksi hanya menerima field yang ia butuhkan —
 * mis. `move` tidak bisa menyelundupkan `reason`.
 */
export const simulationActionSchema = z.discriminatedUnion('action', [
  z.object({
    action: z.literal('assign_driver'),
    driver_id: z.string().uuid('Pilih driver terlebih dahulu.'),
    position: positionSchema,
  }),
  z.object({
    action: z.literal('move'),
    position: positionSchema,
  }),
  z.object({
    action: z.literal('pickup'),
  }),
  z.object({
    action: z.literal('complete'),
  }),
  z.object({
    action: z.literal('cancel'),
    reason: z
      .string()
      .trim()
      .min(5, 'Alasan pembatalan minimal 5 karakter.')
      .max(280, 'Alasan pembatalan maksimal 280 karakter.'),
  }),
]);

export const simulationTopUpSchema = z.object({
  target: z.enum(['driver', 'customer']),
  id: z.string().uuid('Pilih dulu pemilik dompet yang akan diisi.'),
  amount: z.coerce
    .number()
    .int('Nominal top up harus bilangan bulat.')
    .min(1_000, 'Minimal top up Rp 1.000.')
    .max(10_000_000, 'Maksimal top up Rp 10.000.000.'),
});

export type SimulationCreateBody = z.infer<typeof simulationCreateSchema>;
export type SimulationActionBody = z.infer<typeof simulationActionSchema>;
export type SimulationTopUpBody = z.infer<typeof simulationTopUpSchema>;
