import { z } from 'zod';

const passwordSchema = z
  .string()
  .min(8, 'Kata sandi minimal 8 karakter.')
  .max(128, 'Kata sandi maksimal 128 karakter.');

export const registerCustomerSchema = z.object({
  name: z.string().trim().min(3, 'Nama minimal 3 karakter.').max(80),
  email: z.string().trim().toLowerCase().email('Format email tidak valid.').max(120),
  phone: z
    .string()
    .trim()
    .regex(/^(\+62|62|0)8[1-9][0-9]{6,11}$/, 'Nomor telepon Indonesia tidak valid.'),
  password: passwordSchema,
});

export const customerLoginSchema = z.object({
  email: z.string().trim().toLowerCase().email('Format email tidak valid.'),
  password: z.string().min(1, 'Kata sandi wajib diisi.'),
});

/** Login aplikasi driver: telepon + password (pendaftaran dilakukan admin). */
export const driverLoginSchema = z.object({
  phone: z
    .string()
    .trim()
    .regex(/^(\+62|62|0)8[1-9][0-9]{6,11}$/, 'Nomor telepon Indonesia tidak valid.'),
  password: z.string().min(1, 'Kata sandi wajib diisi.'),
});

export const refreshTokenSchema = z.object({
  refresh_token: z.string().trim().min(20, 'Refresh token tidak valid.'),
});

export const staffLoginSchema = z.object({
  email: z.string().trim().toLowerCase().email('Format email tidak valid.'),
  password: z.string().min(1, 'Kata sandi wajib diisi.'),
});

export const createStaffSchema = z.object({
  name: z.string().trim().min(3).max(80),
  email: z.string().trim().toLowerCase().email('Format email tidak valid.'),
  password: passwordSchema,
  role: z.enum(['admin', 'ops', 'finance', 'support']),
});

export type RegisterCustomerBody = z.infer<typeof registerCustomerSchema>;
