import { defineConfig } from 'vitest/config';

/**
 * Env uji ditulis eksplisit supaya test tidak bergantung pada .env lokal.
 *
 * Anotasinya `Record<string, string>` supaya penambahan nilai uji tidak perlu ikut
 * mengubah tipe: yang diuji di sini adalah perilaku kode terhadap nilai itu, bukan
 * kesamaan dengan nilai produksi.
 */
const testEnv: Record<string, string> = {
  NODE_ENV: 'test',
  DATABASE_URL: 'postgresql://test:test@localhost:5432/connect_test?sslmode=require',
  JWT_SECRET: 'test-secret-key-for-unit-tests-minimum-32-bytes',
  // Penyimpanan berkas uji ditulis di dalam proyek (gitignored), supaya uji unggah
  // tidak menyentuh direktori unggahan milik dev/container.
  UPLOAD_DIR: '.vitest-uploads',
  JWT_ISSUER: 'connect-api-test',
  PUBLIC_TZ: 'Asia/Jakarta',
  PUBLIC_APP_NAME: 'Connect',
  DEFAULT_CITY: 'BANDUNG',
  // Origin web yang diizinkan (lihat tests/unit/cors.test.ts): satu rapi, satu
  // sengaja ditulis dengan huruf besar untuk memverifikasi normalisasi casing.
  CORS_ALLOWED_ORIGINS: 'https://app.connect.id,HTTPS://STAGING.CONNECT.ID',
  // Server key Midtrans khusus uji: dipakai menghitung & memeriksa tanda tangan notifikasi.
  // Tidak ada request jaringan di unit test, jadi key ini tidak pernah keluar dari proses.
  MIDTRANS_SERVER_KEY: 'SB-Mid-server-unitTestKey',
  MIDTRANS_IS_PRODUCTION: 'false',
};

export default defineConfig({
  test: {
    environment: 'node',
    include: ['tests/unit/**/*.test.ts'],
    coverage: {
      provider: 'v8',
      include: ['src/server/**', 'src/lib/**'],
    },
    env: testEnv,
  },
  resolve: {
    alias: {
      '@': new URL('./src', import.meta.url).pathname,
    },
  },
});
