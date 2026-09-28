import { AsyncLocalStorage } from 'node:async_hooks';

import { Pool } from 'pg';
import { drizzle } from 'drizzle-orm/node-postgres';

import { env } from '@/env';

import * as schema from './schema';

/** Binding Cloudflare yang tersedia di `cloudflare:workers`. */
export interface DatabaseRuntimeEnv {
  HYPERDRIVE?: { connectionString: string } | undefined;
}

// Tanpa anotasi balik ke Database: ReturnType<typeof createDb> akan melingkar.
function createDb(connectionString: string) {
  // Hyperdrive sudah mengelola pooling koneksi di sisi Cloudflare, jadi yang kita
  // butuh hanya koneksi "segar" per query:
  // - maxUses: 1 -> socket dihancurkan setelah sekali pakai, sehingga tidak pernah
  //   dipakai lintas request context di isolate Workers (penyebab error
  //   "Workers runtime canceled this request ... code had hung").
  // - connectionTimeoutMillis/query_timeout -> gagal cepat, bukan menggantung.
  const pool = new Pool({
    connectionString,
    max: 10,
    maxUses: 1,
    allowExitOnIdle: true,
    connectionTimeoutMillis: 10_000,
    query_timeout: 15_000,
  });
  return drizzle(pool, { schema });
}

export type Database = ReturnType<typeof createDb>;

// Fallback jangka panjang untuk skrip luar request (tsx: db:migrate, db:seed, dll).
let fallback: Database | null = null;
if (env.DATABASE_URL) fallback = createDb(env.DATABASE_URL);

/**
 * Satu pool per request. Pool global yang dipakai lintas request di isolate
 * Cloudflare membuat promise di dalam pg selesai di request context lain, sehingga
 * runtime membatalkan request ("code had hung"). Store ini menempel pada semua
 * async resource yang dibuat selama request berjalan, termasuk rendering streaming.
 */
const requestScope = new AsyncLocalStorage<Database>();

/**
 * Jalankan `fn` dengan scope database milik request sendiri.
 * Dipanggil middleware tiap request: di Cloudflare koneksi lewat binding HYPERDRIVE,
 * fallback ke DATABASE_URL (dev lokal & skrip).
 */
export async function runWithDatabase<T>(
  runtimeEnv: DatabaseRuntimeEnv | undefined,
  fn: () => Promise<T>,
): Promise<T> {
  const connectionString = runtimeEnv?.HYPERDRIVE?.connectionString ?? env.DATABASE_URL;

  // Tanpa koneksi: tetap jalankan request; `resolve()` akan melempar hanya jika
  // ada kode yang benar-benar memakai `db`.
  if (!connectionString) return await fn();

  return await requestScope.run(createDb(connectionString), fn);
}

function resolve(): Database {
  const scoped = requestScope.getStore();
  if (scoped) return scoped;
  if (fallback) return fallback;

  throw new Error(
    'Database belum terhubung: binding HYPERDRIVE (Cloudflare) atau DATABASE_URL (lokal) tidak tersedia.',
  );
}

/**
 * Proxy agar pemakaian `db.select(...)` tetap sama seperti sebelumnya, tetapi
 * menunjuk ke pool milik request yang sedang berjalan (atau fallback untuk skrip).
 */
export const db: Database = new Proxy({} as Database, {
  get(_target, property) {
    const target = resolve();
    const value = Reflect.get(target, property, target);
    return typeof value === 'function' ? value.bind(target) : value;
  },
  has(_target, property) {
    return Reflect.has(resolve(), property);
  },
  set(_target, property, value) {
    const target = resolve();
    return Reflect.set(target, property, value, target);
  },
});
