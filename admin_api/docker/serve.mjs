// Runtime container untuk Connect Admin API — menjalankan worker HASIL BUILD
// (dist/server/entry.mjs) langsung dengan Miniflare, mesin lokal yang sama dengan
// yang dipakai `wrangler dev` di dalam.
//
// Kenapa tidak `wrangler dev`: lapisan ProxyWorker-nya menggantung di dalam
// container (workerd-core menerima koneksi TCP tapi tidak pernah memprosesnya;
// terreproduksi bahkan dengan worker polos — lihat catatan di PROGRESS.md
// "Docker"). Instance Miniflare yang menyajikan user-worker tetap sehat, jadi
// skrip ini memakainya langsung: HTTP + aset, Durable Object OrderChannel,
// R2 (gambar chat), binding Hyperdrive/DATABASE_URL, dan cron semuanya tetap
// berjalan dengan perilaku identik produksi.
//
// Sumber kebenaran konfigurasi: dist/server/wrangler.json (dihasilkan `astro
// build` dari wrangler.jsonc), sehingga perubahan binding di wrangler.jsonc
// otomatis ikut tanpa mengubah skrip ini.

import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { Miniflare, _enableControlEndpoints, convertV4MiniflareOptions } from 'miniflare';

const CONFIG_PATH = process.env.WORKER_CONFIG ?? 'dist/server/wrangler.json';
const SCRIPT_PATH = process.env.WORKER_SCRIPT ?? 'dist/server/entry.mjs';
const HOST = process.env.HOST ?? '0.0.0.0';
const PORT = Number(process.env.PORT ?? 8787);

// Rahasia & konfigurasi aplikasi diambil dari environment container
// (compose: env_file ./.env yang opsional, rahasia hasil generate entrypoint,
// atau `docker run -e ...`). Daftar ini disama-kan dengan ENV_KEYS di
// docker/entrypoint.sh. nodejs_compat mengisi process.env worker dari bindings,
// jadi src/env.ts membacanya tanpa perubahan.
const BINDING_KEYS = [
  'NODE_ENV',
  'DATABASE_URL',
  'CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE',
  'JWT_SECRET',
  'JWT_ISSUER',
  'SESSION_COOKIE_NAME',
  'SESSION_TTL_HOURS',
  'COOKIE_DOMAIN',
  'PUBLIC_APP_NAME',
  'PUBLIC_TZ',
  'DEFAULT_CITY',
  'WS_TOKEN_SECRET',
  'CORS_ALLOWED_ORIGINS',
  'CHAT_IMAGE_PUBLIC_BASE_URL',
  'MIDTRANS_SERVER_KEY',
  'MIDTRANS_CLIENT_KEY',
  'MIDTRANS_IS_PRODUCTION',
  'FCM_SERVICE_ACCOUNT',
  'FCM_PROJECT_ID',
  'GOOGLE_CLIENT_IDS',
];

const cfg = JSON.parse(readFileSync(CONFIG_PATH, 'utf8'));

// Daftar modul ESM: entry.mjs + seluruh chunk hasil build. workerd tidak bisa
// me-resolve import relatif antar-file sendiri, jadi semua .mjs di direktori
// server harus didaftarkan (jumlahnya mengikuti hasil `astro build`).
function collectModules(rootDir) {
  const modules = [];
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else if (entry.name.endsWith('.mjs')) {
        modules.push({ type: 'ESModule', path: full });
      }
    }
  };
  walk(rootDir);
  return modules;
}

const serverDir = resolve(dirname(CONFIG_PATH));

// Aktifkan endpoint kontrol bawaan Miniflare (di antaranya
// /cdn-cgi/local/scheduled untuk menembak Cron Trigger) — tanpa ini semua
// path /cdn-cgi/local/* dibalas 404. Endpoint hanya terbuka di loopback.
_enableControlEndpoints();
// entry.mjs harus modul PERTAMA — konverter Miniflare menurunkan modul utama
// (fetch/scheduled/Durable Object) dari daftar modul.
const modules = [
  { type: 'ESModule', path: resolve(SCRIPT_PATH) },
  ...collectModules(serverDir).filter(
    (module) => resolve(module.path) !== resolve(SCRIPT_PATH),
  ),
];
if (modules.length <= 1) {
  throw new Error(`Modul entry ${SCRIPT_PATH} tidak ditemukan di ${serverDir}`);
}

// Variabel non-rahasia dari wrangler.jsonc; nilai dari environment container
// menimpanya (persis aturan .env-menimpa-vars di wrangler dev).
const bindings = { ...(cfg.vars ?? {}) };
for (const key of BINDING_KEYS) {
  const value = process.env[key];
  if (value !== undefined && value !== '') bindings[key] = value;
}

// Opsi dibagi dua sesuai skema Miniflare: `workers` (per-worker) dan opsi
// bersama di level atas (host/port/persist).
const worker = {
  // Bentuk sumber V4: daftar modul eksplisit (bukan scriptPath tunggal).
  modules,
  modulesRoot: serverDir,
  name: cfg.name,
  compatibilityDate: cfg.compatibility_date,
  compatibilityFlags: cfg.compatibility_flags ?? [],
  bindings,
  // Satu Durable Object per order (kanal realtime WebSocket + hibernation).
  durableObjects: Object.fromEntries(
    (cfg.durable_objects?.bindings ?? []).map((binding) => [binding.name, binding.class_name]),
  ),
  r2Buckets: (cfg.r2_buckets ?? []).map((bucket) => bucket.binding),
  // Cron Trigger offer-scheduler. Miniflare tidak menembaknya otomatis;
  // docker/entrypoint.sh memicunya tiap menit lewat /cdn-cgi/local/scheduled
  // bila AUTO_CRON=true.
  cronTriggers: cfg.triggers?.crons ?? [],
};

// Aset statis (dist/client: /_astro/*.js, gambar) — direktori di wrangler.jsonc
// relatif terhadap lokasi config.
if (cfg.assets?.directory) {
  worker.assets = {
    directory: resolve(dirname(CONFIG_PATH), cfg.assets.directory),
    binding: cfg.assets.binding,
    // Tanpa ini workerd menganggap konfigurasi ini aset-saja dan semua request
    // non-aset dibalas 404 polos (wrangler selalu mengisi routerConfig sendiri).
    routerConfig: {
      has_user_worker: true,
      invoke_user_worker_ahead_of_assets: false,
    },
  };
}

// Hyperdrive lokal: connection string diambil dari env (diturunkan dari
// DATABASE_URL oleh entrypoint). DATABASE_URL tetap ikut di bindings sebagai
// fallback `runWithDatabase` kalau binding tidak tersedia — keduanya menunjuk
// ke Postgres Supabase yang sama.
const connectionString =
  process.env.CLOUDFLARE_HYPERDRIVE_LOCAL_CONNECTION_STRING_HYPERDRIVE ??
  process.env.DATABASE_URL;
if (connectionString && (cfg.hyperdrive ?? []).length > 0) {
  worker.hyperdrives = Object.fromEntries(
    cfg.hyperdrive.map((drive) => [drive.binding, connectionString]),
  );
}

// Bentuk opsi mengikuti V4MiniflareOptions (yang dipakai wrangler), lalu
// dikonversi ke skema internal Miniflare lewat konverter resminya.
const options = {
  host: HOST,
  port: PORT,
  // State (objek R2 + SQLite Durable Object) menetap di .wrangler/state/v3 —
  // direktori yang dipasang sebagai volume di docker-compose.yml.
  resourcePersistencePath: process.env.PERSIST_PATH ?? '.wrangler/state/v3',
  // Aktifkan handler trigger (scheduled/email) di core worker — persis yang
  // selalu dikirim wrangler dev. Tanpa ini /cdn-cgi/local/scheduled 404.
  unsafeTriggerHandlers: true,
  workers: [worker],
};

const mf = new Miniflare(convertV4MiniflareOptions(options));

try {
  const url = await mf.ready;
  console.log(`==> Miniflare (workerd) siap di ${url.origin} (${SCRIPT_PATH})`);
} catch (error) {
  console.error('==> Miniflare gagal dimulai:', error);
  process.exit(1);
}

async function shutdown(signal) {
  console.log(`==> Menerima ${signal}, mematikan Miniflare...`);
  try {
    await mf.dispose();
  } finally {
    process.exit(0);
  }
}

process.on('SIGTERM', () => void shutdown('SIGTERM'));
process.on('SIGINT', () => void shutdown('SIGINT'));
