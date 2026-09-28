import { defineConfig } from 'drizzle-kit';

// drizzle-kit dijalankan dari terminal (bukan runtime Astro), jadi .env dimuat manual.
if (!process.env.DATABASE_URL && typeof process.loadEnvFile === 'function') {
  try {
    process.loadEnvFile('.env');
  } catch {
    // Biarkan validasi di bawah melaporkan variabel yang kurang.
  }
}

if (!process.env.DATABASE_URL) {
  throw new Error('DATABASE_URL wajib diisi untuk drizzle-kit. Salin .env.example ke .env.');
}

export default defineConfig({
  schema: './src/db/schema/index.ts',
  out: './drizzle',
  dialect: 'postgresql',
  dbCredentials: { url: process.env.DATABASE_URL },
  strict: true,
  verbose: true,
});
