import { z } from 'zod';

/**
 * Astro (Vite) tidak mengisi process.env dari file .env, dan nilai import.meta.env
 * ikut di-inline saat build — artinya rahasia bisa ikut terbundel. Karena itu env
 * dibaca dari process.env pada runtime, dengan .env dimuat sekali lewat API Node.
 * Server berjalan sebagai proses Node biasa (VPS), jadi semua konfigurasi datang dari
 * environment container / .env — tidak ada binding platform yang perlu dibaca.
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
  // Wajib untuk server, dev lokal, dan script (migrate/seed).
  DATABASE_URL: z.string().min(1, 'DATABASE_URL tidak boleh kosong').optional(),
  // Penyimpanan berkas gambar (gambar chat, foto & dokumen driver) di disk.
  // Di container: /app/data/uploads (volume). Bawaan lokal: ./uploads.
  UPLOAD_DIR: z.string().trim().min(1).optional(),
  JWT_SECRET: z.string().min(32, 'JWT_SECRET minimal 32 byte acak (openssl rand -base64 48)'),
  JWT_ISSUER: z.string().min(1).default('connect-api'),
  SESSION_COOKIE_NAME: z.string().min(1).default('connect_admin_session'),
  SESSION_TTL_HOURS: z.coerce.number().int().positive().max(72).default(12),
  COOKIE_DOMAIN: z.string().optional(),
  PUBLIC_APP_NAME: z.string().min(1).default('Connect'),
  PUBLIC_TZ: z.string().min(1).default('Asia/Jakarta'),
  DEFAULT_CITY: z.string().min(1).default('Bandung'),
  WS_TOKEN_SECRET: z.string().optional(),
  // --- Realtime (gateway WebSocket Go di container terpisah) -------------------
  // URL internal gateway, mis. http://ws_gateway:8090. Kosong = event realtime
  // dilewati (mis. saat `astro dev`).
  WS_GATEWAY_URL: z.string().trim().url().optional(),
  // Token bersama admin_api ↔ gateway (header `x-internal-token`).
  WS_INTERNAL_TOKEN: z.string().trim().min(16).optional(),
  // Alamat publik gateway untuk klien (mis. wss://ws.connect.id). Kosong = URL
  // tiket memakai host request (hanya cocok kalau gateway berbagi host).
  WS_PUBLIC_BASE_URL: z
    .string()
    .trim()
    .refine(
      (value) => value === '' || /^(https?|wss?):\/\//.test(value),
      'WS_PUBLIC_BASE_URL harus diawali http(s):// atau ws(s)://, atau dikosongkan.',
    )
    .optional(),
  // Origin browser yang boleh membuka kanal realtime **selain** yang sudah diizinkan
  // CORS dan host gateway itu sendiri. Perlu diisi saat gateway punya host terpisah:
  // dashboard tetap mengirim Origin miliknya sendiri.
  WS_ALLOWED_ORIGINS: z.string().optional(),
  // Daftar origin aplikasi web yang boleh memanggil /api/v1/* (dipisah koma).
  // Kosong = hanya klien native + localhost yang diizinkan (lihat src/lib/http/cors.ts).
  CORS_ALLOWED_ORIGINS: z.string().optional(),
  // Alamat publik penyimpanan gambar (mis. Nginx/CDN di depan volume unggahan), seperti
  // "https://cdn.connect.id". Kosong = gambar disajikan lewat endpoint aplikasi yang
  // memeriksa hak akses — bawaan aman (lihat server/chat-image.service.ts).
  CHAT_IMAGE_PUBLIC_BASE_URL: z
    .string()
    .trim()
    .refine(
      (value) => value === '' || /^https?:\/\//.test(value),
      'CHAT_IMAGE_PUBLIC_BASE_URL harus diawali http:// atau https://, atau dikosongkan.',
    )
    .optional(),
  // --- Pembayaran (top up saldo driver) ---------------------------------------------
  // Midtrans Snap. Kosong = fitur top up mati dengan pesan yang jelas
  // (`PAYMENT_GATEWAY_UNAVAILABLE`), bukan gagal dengan cara yang menyesatkan — saldo dan
  // mutasi tetap berfungsi, karena keduanya tidak butuh gateway.
  MIDTRANS_SERVER_KEY: z.string().trim().optional(),
  MIDTRANS_CLIENT_KEY: z.string().trim().optional(),
  // Sandbox vs produksi. Dikosongkan = sandbox, karena salah pilih ke produksi berarti
  // transaksi nyata; aman-nya adalah default yang tidak memindahkan uang siapa pun.
  MIDTRANS_IS_PRODUCTION: z
    .enum(['true', 'false'])
    .default('false')
    .transform((value) => value === 'true'),
  // --- Notifikasi push (FCM) ---------------------------------------------------------
  // Kredensial service account Firebase (isi JSON, satu baris). Kosong = pengiriman push
  // dimatikan dengan aman: token perangkat tetap boleh didaftarkan, tetapi tidak ada
  // notifikasi yang dikirim — driver tetap menerima tawaran lewat kanal realtime seperti
  // sebelumnya. Ini sengaja bukan error, karena fitur inti tidak boleh mati hanya karena
  // kredensial eksternal belum diisi.
  FCM_SERVICE_ACCOUNT: z.string().trim().optional(),
  /** Project id Firebase; kalau kosong diambil dari `project_id` di service account. */
  FCM_PROJECT_ID: z.string().trim().optional(),
  // --- Masuk dengan Google (aplikasi driver) ------------------------------------------
  // Daftar OAuth Client ID (Google) yang diizinkan memakai `POST /driver/auth/google`,
  // dipisah koma — minimal berisi **Web client ID** yang dipakai `google_sign_in` sebagai
  // `serverClientId`, karena `aud` ID token menunjuk ke situ. Client ID Android/iOS juga
  // boleh dicantumkan untuk berjaga. Kosong = login Google mati dengan pesan jelas
  // (`GOOGLE_SIGNIN_UNAVAILABLE`), sementara login telepon tetap berjalan seperti biasa.
  // Panduan membuatnya ada di docs/google_signin.md.
  GOOGLE_CLIENT_IDS: z.string().trim().optional(),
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
