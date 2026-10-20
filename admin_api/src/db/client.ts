import { Pool } from 'pg';
import { drizzle } from 'drizzle-orm/node-postgres';

import { env } from '@/env';

import * as schema from './schema';

// Tanpa anotasi balik ke Database: ReturnType<typeof createDb> akan melingkar.
function createDb(connectionString: string) {
  // Di VPS aplikasi berjalan sebagai satu proses panjang umur, jadi cukup satu pool
  // bersama untuk seluruh request (dulu satu pool per request karena isolate Workers
  // tidak boleh memakai koneksi lintas request).
  //
  // connectionTimeoutMillis/query_timeout membuat kegagalan jaringan terlihat cepat,
  // bukan menggantung sampai klien menyerah.
  const pool = new Pool({
    connectionString,
    max: 10,
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 10_000,
    query_timeout: 15_000,
  });
  return drizzle(pool, { schema });
}

export type Database = ReturnType<typeof createDb>;

let database: Database | null = null;

function resolve(): Database {
  if (!env.DATABASE_URL) {
    throw new Error('Database belum terhubung: DATABASE_URL tidak tersedia.');
  }

  database ??= createDb(env.DATABASE_URL);
  return database;
}

/**
 * Proxy agar pemakaian `db.select(...)` tetap sama dari mana pun, tetapi koneksi baru
 * dibuat saat benar-benar dipakai — `db:seed` dan unit test tidak membuka pool hanya
 * karena modulnya diimpor.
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

/** Menutup pool — dipakai saat shutdown supaya koneksi tidak menggantung. */
export async function closeDatabase(): Promise<void> {
  if (!database) return;

  const closing = database;
  database = null;

  // Pool milik drizzle tidak diekspos langsung; `$client` menunjuk instance pg Pool-nya.
  await (closing as unknown as { $client: Pool }).$client.end();
}
