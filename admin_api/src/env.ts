import { z } from 'zod';

/**
 * Astro (Vite) tidak mengisi process.env dari file .env, dan nilai import.meta.env
 * ikut di-inline saat build — artinya rahasia bisa ikut terbundel. Karena itu env
 * dibaca dari process.env pada runtime, dengan .env dimuat sekali lewat API Node.
 * Di Cloudflare Workers, process.env terisi otomatis dari vars + secrets Worker
 * (nodejs_compat_populate_process_env, aktif sejak compatibility date 2025-04-01);
 * koneksi DB-nya lewat binding HYPERDRIVE, jadi DATABASE_URL boleh kosong di sana.
 */
function loadDotEnvIfNeeded(): void {
  if (process.env.DATABASE_URL) return;
  if (typeof process.loadEnvFile !== 'function') return;

  try {
    process.loadEnvFile('.env');
  } catch {
    // .env tidak ada: biarkan validasi di bawah melaporkan variabel yang kurang.
  }
}

loadDotEnvIfNeeded();

const EnvSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  // Opsional: wajib hanya untuk dev lokal & script (migrate/seed). Di Workers pakai HYPERDRIVE.
  DATABASE_URL: z.string().min(1, 'DATABASE_URL tidak boleh kosong').optional(),
  JWT_SECRET: z.string().min(32, 'JWT_SECRET minimal 32 byte acak (openssl rand -base64 48)'),
  JWT_ISSUER: z.string().min(1).default('connect-api'),
  SESSION_COOKIE_NAME: z.string().min(1).default('connect_admin_session'),
  SESSION_TTL_HOURS: z.coerce.number().int().positive().max(72).default(12),
  COOKIE_DOMAIN: z.string().optional(),
  PUBLIC_APP_NAME: z.string().min(1).default('Connect'),
  PUBLIC_TZ: z.string().min(1).default('Asia/Jakarta'),
  DEFAULT_CITY: z.string().min(1).default('BANDUNG'),
  WS_TOKEN_SECRET: z.string().optional(),
  // Daftar origin aplikasi web yang boleh memanggil /api/v1/* (dipisah koma).
  // Kosong = hanya klien native + localhost yang diizinkan (lihat src/lib/http/cors.ts).
  CORS_ALLOWED_ORIGINS: z.string().optional(),
  // Alamat publik bucket gambar chat (r2.dev atau custom domain), mis.
  // "https://pub-xxxxxxxx.r2.dev". Kosong = gambar disajikan lewat endpoint Worker — itu
  // keadaan dev, karena `wrangler dev` menaruh objek R2 secara lokal sehingga alamat
  // publik bucket produksi tidak akan menemukannya (lihat server/chat-image.service.ts).
  CHAT_IMAGE_PUBLIC_BASE_URL: z
    .string()
    .trim()
    .refine(
      (value) => value === '' || /^https?:\/\//.test(value),
      'CHAT_IMAGE_PUBLIC_BASE_URL harus diawali http:// atau https://, atau dikosongkan.',
    )
    .optional(),
});

export type Env = z.infer<typeof EnvSchema>;

function loadEnv(source: NodeJS.ProcessEnv): Env {
  const parsed = EnvSchema.safeParse(source);

  if (!parsed.success) {
    const problems = parsed.error.issues
      .map((issue) => `  - ${issue.path.join('.') || '(root)'}: ${issue.message}`)
      .join('\n');
    throw new Error(
      `Environment tidak valid, server tidak dijalankan:\n${problems}\n\nSalin .env.example ke .env lalu isi nilainya.`,
    );
  }

  return parsed.data;
}

export const env: Env = loadEnv(process.env);
