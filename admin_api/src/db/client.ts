import { Pool } from 'pg';
import { drizzle } from 'drizzle-orm/node-postgres';

import { env } from '@/env';

import * as schema from './schema';

// Koneksi TCP biasa: jalan untuk Postgres lokal maupun Neon (tanpa driver HTTP khusus).
const pool = new Pool({ connectionString: env.DATABASE_URL, max: 10 });

export const db = drizzle(pool, { schema });

export type Database = typeof db;
