import { z } from 'zod';

import {
  DRIVER_TOPUP_MAX_AMOUNT,
  DRIVER_TOPUP_MIN_AMOUNT,
  DRIVER_TOPUP_STATUSES,
} from '@/types/driver-money';

import { cursorQuerySchema, optionalQuery } from './orders';

export const driverLedgerQuerySchema = cursorQuerySchema;

/** Riwayat top up driver (aplikasi): kunci halaman yang sama dengan daftar lain. */
export const driverTopupListQuerySchema = cursorQuerySchema;

/**
 * Filter daftar top up di dashboard staf. `driver_id` disaring di sini karena halaman detail
 * driver menaut ke daftar ini; nama driver bisa berubah, idnya tidak.
 */
export const driverTopupAdminQuerySchema = cursorQuerySchema.extend({
  status: optionalQuery(z.enum(DRIVER_TOPUP_STATUSES)),
  driver_id: optionalQuery(z.string().uuid()),
});

export const driverTopupIdParamSchema = z.object({
  id: z.string().uuid('ID top up tidak valid.'),
});

/**
 * Nominal top up divalidasi di dua tempat dengan sengaja: di sini (bentuk permintaan) dan di
 * layanan (aturan uang). Keduanya memakai konstanta yang sama, jadi tidak ada versi kedua yang
 * bisa menyimpang — dan pesan 400-nya tetap muncul sebelum menyentuh database.
 */
export const driverTopupSchema = z.object({
  amount: z
    .number()
    .int('Nominal top up harus bilangan bulat rupiah.')
    .min(DRIVER_TOPUP_MIN_AMOUNT, 'Nominal top up di bawah batas minimum.')
    .max(DRIVER_TOPUP_MAX_AMOUNT, 'Nominal top up melebihi batas maksimum.'),
});

/**
 * Notifikasi pembayaran dari Midtrans.
 *
 * `gross_amount` **wajib** string, bukan angka: nilai itu ikut dihitung di dalam
 * `signature_key`, jadi bentuk aslinya (termasuk desimal `"20000.00"`) tidak boleh diubah
 * sebelum diverifikasi. Memaksanya jadi number di sini akan mematahkan verifikasinya.
 */
export const midtransNotificationSchema = z.object({
  order_id: z.string().trim().min(1),
  status_code: z.string().trim().min(1),
  gross_amount: z.string().trim().min(1),
  signature_key: z.string().trim().min(1),
  transaction_status: z.string().trim().min(1),
  fraud_status: z.string().trim().optional(),
});
