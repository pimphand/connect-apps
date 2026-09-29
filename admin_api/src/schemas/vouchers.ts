import { z } from 'zod';

import { cursorQuerySchema, optionalQuery } from './orders';

export const voucherListQuerySchema = cursorQuerySchema.extend({
  active: optionalQuery(z.enum(['true', 'false']).transform((value) => value === 'true')),
  search: optionalQuery(z.string().trim().min(2).max(32)),
});

const rupiahAmount = z.coerce.number().int('Nilai harus bilangan bulat rupiah.').min(0);

/** Form HTML mengirim string; "false" tidak boleh dianggap true. */
const booleanish = z
  .union([z.boolean(), z.enum(['true', 'false', 'on', 'off']) ])
  .transform((value) => value === true || value === 'true' || value === 'on');

export const createVoucherSchema = z
  .object({
    code: z
      .string()
      .trim()
      .min(3, 'Kode voucher minimal 3 karakter.')
      .max(32)
      .regex(/^[A-Za-z0-9_-]+$/, 'Kode voucher hanya boleh huruf, angka, tanda hubung, dan garis bawah.'),
    description: z.string().trim().min(5, 'Deskripsi minimal 5 karakter.').max(140),
    type: z.enum(['fixed', 'percent']),
    value: rupiahAmount,
    max_discount: rupiahAmount.nullable().optional(),
    min_fare: rupiahAmount,
    quota: z.coerce.number().int().min(1, 'Kuota minimal 1.').max(1_000_000),
    starts_at: z.coerce.date(),
    ends_at: z.coerce.date(),
    is_active: booleanish,
  })
  .refine((value) => value.ends_at > value.starts_at, {
    message: 'Masa berakhir harus setelah masa mulai.',
    path: ['ends_at'],
  })
  .refine((value) => (value.type === 'percent' ? value.value <= 100 : true), {
    message: 'Diskon persentase maksimal 100.',
    path: ['value'],
  });

export const updateVoucherSchema = z.object({
  id: z.string().uuid(),
  description: z.string().trim().min(5).max(140).optional(),
  value: rupiahAmount.optional(),
  max_discount: rupiahAmount.nullable().optional(),
  min_fare: rupiahAmount.optional(),
  quota: z.coerce.number().int().min(1).optional(),
  starts_at: z.coerce.date().optional(),
  ends_at: z.coerce.date().optional(),
  is_active: booleanish.optional(),
});

/**
 * `fare` **opsional**: layar Promo menanyakan voucher yang tersedia tanpa tarif
 * tertentu (pengguna belum memilih titik jemput/tujuan). Tanpa `fare`, penyaringan
 * minimum transaksi dilewati dan `discount` bernilai `null` — perkiraan diskon baru
 * bisa dihitung setelah tarifnya diketahui.
 */
export const availableVouchersQuerySchema = z.object({
  fare: optionalQuery(z.coerce.number().int().min(0)),
});

export type CreateVoucherInputSchema = z.infer<typeof createVoucherSchema>;
