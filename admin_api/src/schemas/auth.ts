import { z } from 'zod';

import { VEHICLE_TYPES } from '@/types/orders';

const passwordSchema = z
  .string()
  .min(8, 'Kata sandi minimal 8 karakter.')
  .max(128, 'Kata sandi maksimal 128 karakter.');

/** Nomor telepon Indonesia untuk driver; pola yang sama dipakai klien (login & daftar). */
const driverPhoneSchema = z
  .string()
  .trim()
  .regex(/^(\+62|62|0)8[1-9][0-9]{6,11}$/, 'Nomor telepon Indonesia tidak valid.');

/**
 * Nomor polisi driver. Dinormalisasi di sini (hapus spasi, huruf besar) supaya bentuk yang
 * divalidasi sama dengan yang tersimpan — persis seperti pendaftaran biasa.
 */
const driverPlateSchema = z
  .string()
  .trim()
  .transform((value) => value.replace(/\s+/g, '').toUpperCase())
  .pipe(
    z
      .string()
      .regex(/^[A-Z]{1,2}[0-9]{1,4}[A-Z]{1,3}$/, 'Nomor polisi tidak valid (contoh: D 1234 ABC).'),
  );

export const registerCustomerSchema = z.object({
  name: z.string().trim().min(3, 'Nama minimal 3 karakter.').max(80),
  email: z.string().trim().toLowerCase().email('Format email tidak valid.').max(120),
  phone: z
    .string()
    .trim()
    .regex(/^(\+62|62|0)8[1-9][0-9]{6,11}$/, 'Nomor telepon Indonesia tidak valid.'),
  password: passwordSchema,
});

/**
 * Metadata perangkat yang dikirim aplikasi saat login, untuk audit.
 *
 * Semua field opsional: server menyimpan apa yang ada. Klien lama (atau web yang tidak
 * bisa membaca model perangkat) tetap bisa masuk tanpa mengirim apa pun.
 */
/**
 * Ubah profil penumpang (`PATCH /api/v1/me`).
 *
 * Hanya nama dan telepon. Email sengaja **tidak** bisa diubah di sini: ia identitas masuk, dan
 * menggantinya adalah alur lain (butuh verifikasi alamat baru). Telepon wajib unik antar-
 * pengguna — dicek di service sebelum disimpan.
 */
export const updateCustomerProfileSchema = z.object({
  name: z.string().trim().min(3, 'Nama minimal 3 karakter.').max(80),
  phone: z
    .string()
    .trim()
    .regex(/^(\+62|62|0)8[1-9][0-9]{6,11}$/, 'Nomor telepon Indonesia tidak valid.'),
});

export const loginDeviceSchema = z
  .object({
    platform: z.string().trim().max(40),
    brand: z.string().trim().max(80),
    model: z.string().trim().max(120),
    os_name: z.string().trim().max(60),
    os_version: z.string().trim().max(60),
    app_version: z.string().trim().max(40),
    cpu_cores: z.coerce.number().int().min(1).max(64),
  })
  .partial();

export const customerLoginSchema = z.object({
  email: z.string().trim().toLowerCase().email('Format email tidak valid.'),
  password: z.string().min(1, 'Kata sandi wajib diisi.'),
  device: loginDeviceSchema.optional(),
});

/** Login aplikasi driver: telepon + password. */
export const driverLoginSchema = z.object({
  phone: driverPhoneSchema,
  password: z.string().min(1, 'Kata sandi wajib diisi.'),
  device: loginDeviceSchema.optional(),
});

/**
 * Pendaftaran mandiri driver dari aplikasi.
 *
 * Berbeda dari penumpang, driver tidak memakai email — masuknya dengan nomor telepon, jadi
 * hanya nomor itu yang unik. Kendaraannya dipilih di antara jenis yang dilayani sistem
 * (`VEHICLE_TYPES`): motor atau mobil. Jenis itu yang menentukan layanan yang bisa ia terima,
 * jadi daftar ini harus sejalan dengan peta layanan↔kendaraan di `types/orders.ts`.
 *
 * Plat dinormalkan di klien (huruf besar, tanpa spasi) sebelum divalidasi, dan polanya
 * longgar — yang penting bentuknya masuk akal, bukan plat mana pun yang valid di Samsat.
 */
export const registerDriverSchema = z.object({
  name: z.string().trim().min(3, 'Nama minimal 3 karakter.').max(80),
  phone: driverPhoneSchema,
  password: passwordSchema,
  vehicle_type: z.enum(VEHICLE_TYPES),
  plate_number: driverPlateSchema,
});

/**
 * Login/daftar lewat Google (`POST /api/v1/driver/auth/google`).
 *
 * Satu-satunya field yang selalu wajib adalah `id_token` hasil `google_sign_in`. Empat field
 * sisanya **berkumpulan atau tidak sama sekali**: mereka hanya dikirim saat akun Google itu
 * belum punya baris driver, yaitu setelah server menjawab `GOOGLE_PROFILE_REQUIRED` — bentuk
 * "lengkapi pendaftaran" yang sama dengan pendaftaran biasa, hanya sandinya yang tidak
 * diminta karena driver selanjutnya masuk lewat Google.
 */
export const driverGoogleSigninSchema = z
  .object({
    id_token: z.string().trim().min(20, 'Token Google tidak valid.').max(16_384),
    device: loginDeviceSchema.optional(),
    name: z.string().trim().min(3, 'Nama minimal 3 karakter.').max(80).optional(),
    phone: driverPhoneSchema.optional(),
    vehicle_type: z.enum(VEHICLE_TYPES).optional(),
    plate_number: driverPlateSchema.optional(),
  })
  .superRefine((value, ctx) => {
    const fields = ['name', 'phone', 'vehicle_type', 'plate_number'] as const;
    const filled = fields.filter((field) => value[field] !== undefined);
    if (filled.length === 0 || filled.length === fields.length) return;

    ctx.addIssue({
      code: z.ZodIssueCode.custom,
      path: ['phone'],
      message: 'Lengkapi nama, nomor telepon, jenis kendaraan, dan nomor polisi sekaligus.',
    });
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
export type RegisterDriverBody = z.infer<typeof registerDriverSchema>;
export type LoginDeviceBody = z.infer<typeof loginDeviceSchema>;
