import { env } from '@/env';

/**
 * CORS untuk klien berbasis browser (aplikasi penumpang/driver versi **web**).
 *
 * Kenapa perlu: klien native (Flutter Android/iOS/desktop) tidak mengirim `Origin`
 * dan tidak tunduk pada kebijakan same-origin, sementara browser menolak respons
 * lintas origin tanpa header `Access-Control-Allow-*`. Sebelum ini, satu-satunya
 * klien yang bisa memakai `/api/v1/*` adalah klien native.
 *
 * Aturan yang dipakai (aman secara bawaan / secure by default):
 *
 * 1. Origin yang diizinkan **hanya** yang terdaftar di `CORS_ALLOWED_ORIGINS`
 *    (dipisah koma) — bukan `*`.
 * 2. Origin `localhost`/`127.0.0.1`/`::1` (port apa pun) selalu diizinkan karena
 *    `flutter run -d chrome` memilih port acak, dan mengizinkannya tidak menambah
 *    risiko: API ini memakai Bearer token (tanpa cookie), jadi tidak ada konteks
 *    otentikasi otomatis yang bisa dibajak halaman lokal.
 * 3. Request **tanpa** `Origin` (klien native, curl) tetap seperti sebelumnya.
 * 4. Origin yang tidak diizinkan **tidak** diberi header CORS sama sekali dan
 *    ditolak seperti cross-site request biasa (CSRF tetap terlindungi, lihat
 *    `isCrossSiteForbidden()` di `src/middleware.ts`).
 *
 * `Access-Control-Allow-Credentials` sengaja tidak dikirim: aplikasi memakai token
 * di header, bukan cookie.
 */

/** Header yang boleh dikirim klien mobile/web. */
const ALLOWED_HEADERS = [
  'authorization',
  'content-type',
  'idempotency-key',
  // Dipakai jalur WebSocket (native/klien yang tidak bisa memakai query param).
  'x-channel-ticket',
  'x-request-id',
];

const ALLOWED_METHODS = ['GET', 'POST', 'PATCH', 'DELETE', 'OPTIONS'];

/** Cache preflight di browser selama 24 jam (mengurangi trafik OPTIONS). */
const PREFLIGHT_MAX_AGE_SECONDS = 86_400;

/** Origin yang terdaftar di env (`CORS_ALLOWED_ORIGINS`), sudah dinormalkan. */
export function configuredOrigins(): string[] {
  return (env.CORS_ALLOWED_ORIGINS ?? '')
    .split(',')
    .map((origin) => origin.trim().toLowerCase())
    .filter((origin) => origin.length > 0);
}

/** `http://localhost:PORT`, `http://127.0.0.1:PORT`, `http://[::1]:PORT`. */
export function isLocalDevelopmentOrigin(origin: string): boolean {
  return /^https?:\/\/(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$/.test(origin.trim().toLowerCase());
}

/**
 * Mengembalikan origin apa adanya bila diizinkan, `null` bila tidak.
 *
 * Echo nilai asli (bukan versi lowercase) karena browser membandingkan string
 * origin secara case-sensitive.
 */
export function allowedCorsOrigin(origin: string | null): string | null {
  if (origin === null || origin.trim().length === 0) return null;

  const normalized = origin.trim().toLowerCase();
  if (isLocalDevelopmentOrigin(normalized)) return origin;
  if (configuredOrigins().includes(normalized)) return origin;

  return null;
}

/** Header CORS untuk respons biasa maupun preflight. */
export function corsHeaders(origin: string): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': origin,
    // Respons berbeda per origin → jangan disimpan sebagai satu entri cache bersama.
    Vary: 'Origin',
    'Access-Control-Expose-Headers': 'x-request-id',
  };
}

/**
 * Menutup preflight `OPTIONS` sebelum masuk ke router Astro (router tidak punya
 * handler `OPTIONS`, tanpa ini browser akan menerima 404 dan menggagalkan request).
 */
export function corsPreflightResponse(origin: string): Response {
  return new Response(null, {
    status: 204,
    headers: {
      ...corsHeaders(origin),
      'Access-Control-Allow-Methods': ALLOWED_METHODS.join(', '),
      'Access-Control-Allow-Headers': ALLOWED_HEADERS.join(', '),
      'Access-Control-Max-Age': String(PREFLIGHT_MAX_AGE_SECONDS),
      'Cache-Control': 'no-store',
    },
  });
}

/** `true` bila request ini preflight CORS (ada `Access-Control-Request-Method`). */
export function isCorsPreflight(request: Request): boolean {
  return request.method === 'OPTIONS' && request.headers.has('access-control-request-method');
}

/** Daftar nilai yang dipakai dokumentasi & pengujian. */
export const CORS_ALLOWED_METHODS = [...ALLOWED_METHODS];
export const CORS_ALLOWED_HEADER_NAMES = [...ALLOWED_HEADERS];
