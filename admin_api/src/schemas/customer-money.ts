import { z } from 'zod';

import {
  CUSTOMER_TOPUP_MAX_AMOUNT,
  CUSTOMER_TOPUP_MIN_AMOUNT,
  CUSTOMER_TOPUP_STATUSES,
} from '@/types/customer-money';

import { cursorQuerySchema, optionalQuery } from './orders';

export const customerTopupIdParamSchema = z.object({
  id: z.string().uuid('ID top up tidak valid.'),
});

/** Riwayat isi saldo penumpang: kunci halaman yang sama dengan daftar lain. */
export const customerTopupListQuerySchema = cursorQuerySchema;

/** Mutasi saldo penumpang: kunci halaman yang sama dengan daftar lain. */
export const customerLedgerQuerySchema = cursorQuerySchema;

/**
 * Filter daftar top up penumpang di dashboard staf. `user_id` disaring di sini karena halaman
 * detail penumpang menaut ke daftar ini; nama bisa berubah, idnya tidak.
 */
export const customerTopupAdminQuerySchema = cursorQuerySchema.extend({
  status: optionalQuery(z.enum(CUSTOMER_TOPUP_STATUSES)),
  user_id: optionalQuery(z.string().uuid()),
});

/**
 * Nominal top up divalidasi di dua tempat dengan sengaja: di sini (bentuk permintaan) dan di
 * layanan (aturan uang). Keduanya memakai konstanta yang sama, jadi tidak ada versi kedua yang
 * bisa menyimpang — dan pesan 400-nya tetap muncul sebelum menyentuh database.
 */
export const customerTopupSchema = z.object({
  amount: z
    .number()
    .int('Nominal top up harus bilangan bulat rupiah.')
    .min(CUSTOMER_TOPUP_MIN_AMOUNT, 'Nominal top up di bawah batas minimum.')
    .max(CUSTOMER_TOPUP_MAX_AMOUNT, 'Nominal top up melebihi batas maksimum.'),
});
