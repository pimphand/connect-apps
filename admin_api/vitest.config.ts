import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    environment: 'node',
    include: ['tests/unit/**/*.test.ts'],
    coverage: {
      provider: 'v8',
      include: ['src/server/**', 'src/lib/**'],
    },
    // Env uji ditulis eksplisit supaya test tidak bergantung pada .env lokal.
    env: {
      NODE_ENV: 'test',
      DATABASE_URL: 'postgresql://test:test@localhost:5432/connect_test?sslmode=require',
      JWT_SECRET: 'test-secret-key-for-unit-tests-minimum-32-bytes',
      JWT_ISSUER: 'connect-api-test',
      PUBLIC_TZ: 'Asia/Jakarta',
      PUBLIC_APP_NAME: 'Connect',
      DEFAULT_CITY: 'BANDUNG',
      // Origin web yang diizinkan (lihat tests/unit/cors.test.ts): satu rapi, satu
      // sengaja ditulis dengan huruf besar untuk memverifikasi normalisasi casing.
      CORS_ALLOWED_ORIGINS: 'https://app.connect.id,HTTPS://STAGING.CONNECT.ID',
    },
  },
  resolve: {
    alias: {
      '@': new URL('./src', import.meta.url).pathname,
    },
  },
});
