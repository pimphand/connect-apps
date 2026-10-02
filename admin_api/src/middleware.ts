import type { APIContext } from 'astro';
import { defineMiddleware } from 'astro:middleware';
// Binding Cloudflare (HYPERDRIVE) — `Astro.locals.runtime.env` sudah dihapus di Astro 6.
import { env as cloudflareEnv } from 'cloudflare:workers';

import { runWithDatabase, type DatabaseRuntimeEnv } from '@/db/client';
import {
  resolveDashboardSession,
  sessionCookieName,
  type StaffPrincipal,
} from '@/lib/auth/session';
import {
  allowedCorsOrigin,
  corsHeaders,
  corsPreflightResponse,
  isCorsPreflight,
} from '@/lib/http/cors';
import { createRequestId, runWithRequestId } from '@/lib/http/context';
import { fail } from '@/lib/http/envelope';
import { isAppError, unauthorized } from '@/lib/http/errors';
import { consumeFlash } from '@/lib/flash';
import { readCookie } from '@/lib/http/request';
import { logger } from '@/lib/logging';

// `/simulasi` bukan bagian dari menu dashboard (halaman uji coba, sengaja tidak dipasang
// di sidebar) tetapi tetap halaman internal: sesi staf wajib ada di sini juga.
const STAFF_ONLY_PREFIXES = ['/dashboard', '/api/dashboard', '/api/v1/admin', '/simulasi'];

export const onRequest = defineMiddleware(async (context, next) => {
  const { pathname } = context.url;
  const isApiRequest = pathname.startsWith('/api/');

  // CORS hanya di permukaan API: aplikasi penumpang/driver versi **web** perlu
  // memanggil `/api/v1/*` lintas origin, sementara halaman dashboard tetap
  // same-origin. Origin yang tidak terdaftar tidak mendapat header CORS sama sekali.
  // Lihat src/lib/http/cors.ts untuk kebijakannya.
  const corsOrigin = isApiRequest ? allowedCorsOrigin(context.request.headers.get('origin')) : null;

  // Preflight harus dijawab di sini — router Astro tidak punya handler `OPTIONS`,
  // jadi tanpa short-circuit browser menerima 404 dan menggagalkan request.
  if (corsOrigin !== null && isCorsPreflight(context.request)) {
    return corsPreflightResponse(corsOrigin);
  }

  // CSRF: browser selalu mengirim Origin pada POST, jadi request lintas origin ditolak
  // kecuali origin-nya terdaftar di allowlist CORS. Klien native (aplikasi Flutter)
  // tidak mengirim Origin dan tidak memicu CSRF.
  if (isCrossSiteForbidden(context.request, context.url, corsOrigin)) {
    return new Response(`Cross-site ${context.request.method} requests are forbidden`, {
      status: 403,
      headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  }

  const requestId = context.request.headers.get('x-request-id') ?? createRequestId();
  const startedAt = Date.now();

  context.locals.requestId = requestId;
  context.locals.staff = null;

  // Di Cloudflare, koneksi DB disediakan binding Hyperdrive (bukan DATABASE_URL).
  // Satu pool per request: pool global dipakai lintas request context di isolate
  // Workers dan membuat request sesekali menggantung (lihat src/db/client.ts).
  return runWithDatabase(cloudflareEnv as DatabaseRuntimeEnv, () =>
    runWithRequestId(requestId, async () => {
      try {
        if (STAFF_ONLY_PREFIXES.some((prefix) => pathname.startsWith(prefix))) {
          const staff = await resolveStaffSession(context.request);

          if (!staff) {
            if (isApiRequest) return withHeaders(fail(unauthorized()), requestId, corsOrigin);
            return context.redirect(
              `/login?next=${encodeURIComponent(pathname + context.url.search)}`,
            );
          }

          context.locals.staff = staff;
        }

        // Pesan sekali-tampil diambil **dan dihapus** di sini, sebelum halaman dirender.
        // Kalau pembacaan dilakukan di komponen, runtime Cloudflare bisa sudah men-flush header
        // response saat komponen jalan sehingga `Set-Cookie` penghapusnya hilang dan pesan itu
        // muncul lagi di setiap muat ulang. Hanya permintaan halaman (bukan API) yang perlu pesan.
        context.locals.flash = isApiRequest ? null : consumeFlash(context.cookies);

        const response = await next();
        logRequest(context, response.status, startedAt);

        return withHeaders(response, requestId, corsOrigin);
      } catch (error) {
        const duration = Date.now() - startedAt;
        const status = isAppError(error) ? error.status : 500;

        if (status >= 500) {
          logger.error('request_failed', {
            request_id: requestId,
            route: pathname,
            method: context.request.method,
            status,
            duration_ms: duration,
            code: isAppError(error) ? error.code : 'UNEXPECTED_ERROR',
            error: error instanceof Error ? error.message : String(error),
            stack: error instanceof Error ? error.stack : undefined,
          });
        } else {
          logger.warn('request_rejected', {
            request_id: requestId,
            route: pathname,
            method: context.request.method,
            status,
            duration_ms: duration,
            code: isAppError(error) ? error.code : 'UNEXPECTED_ERROR',
          });
        }

        if (isApiRequest) return withHeaders(fail(error), requestId, corsOrigin);

        return withHeaders(
          new Response(errorPage(status), {
            status,
            headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' },
          }),
          requestId,
          corsOrigin,
        );
      }
    }),
  );
});

async function resolveStaffSession(request: Request): Promise<StaffPrincipal | null> {
  const token = readCookie(request, sessionCookieName());
  if (!token) return null;

  const staff = await resolveDashboardSession(token);
  if (!staff || staff.status !== 'active') return null;

  return staff;
}

function withHeaders(
  response: Response,
  requestId: string,
  corsOrigin: string | null = null,
): Response {
  const headers = new Headers(response.headers);
  headers.set('X-Request-Id', requestId);
  headers.set('X-Content-Type-Options', 'nosniff');
  headers.set('Referrer-Policy', 'strict-origin-when-cross-origin');
  headers.set('X-Frame-Options', 'DENY');
  headers.set('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');

  if (corsOrigin !== null) {
    for (const [name, value] of Object.entries(corsHeaders(corsOrigin))) {
      // `Vary` digabung, bukan ditimpa: Astro bisa menambah nilainya sendiri.
      if (name.toLowerCase() === 'vary' && headers.has('Vary')) {
        const existing = headers.get('Vary') ?? '';
        if (!existing.toLowerCase().includes('origin')) {
          headers.set('Vary', `${existing}, Origin`);
        }
        continue;
      }

      headers.set(name, value);
    }
  }

  if (process.env.NODE_ENV === 'production') {
    headers.set('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
  }

  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

/** Log terstruktur: tanpa PII, tanpa body request. */
function logRequest(context: APIContext, status: number, startedAt: number): void {
  logger.info('request', {
    request_id: context.locals.requestId,
    route: context.url.pathname,
    method: context.request.method,
    status,
    duration_ms: Date.now() - startedAt,
    actor_type: context.locals.staff ? 'staff' : undefined,
    actor_id: context.locals.staff?.id,
  });
}

const SAFE_METHODS = new Set(['GET', 'HEAD', 'OPTIONS']);

/**
 * Pengganti `security.checkOrigin` Astro (lihat astro.config.mjs).
 *
 * Aturan: method tidak aman dengan header `Origin` harus same-origin; request
 * tanpa `Origin` diizinkan karena hanya klien native (Flutter/curl) yang tidak
 * mengirimnya — sedangkan browser selalu mengirim `Origin` pada POST sehingga
 * cross-site request forgery tetap terblokir untuk form dashboard.
 */
function isCrossSiteForbidden(
  request: Request,
  url: URL,
  corsOrigin: string | null = null,
): boolean {
  if (SAFE_METHODS.has(request.method)) return false;

  const origin = request.headers.get('origin');
  if (origin === null) return false;

  // Origin terdaftar di allowlist CORS → lintas origin yang disengaja (aplikasi web).
  if (corsOrigin !== null) return false;

  return origin !== url.origin;
}

function errorPage(status: number): string {
  const heading = status === 404 ? 'Halaman tidak ditemukan' : 'Terjadi kesalahan';
  const message =
    status === 404
      ? 'Halaman ini tidak ada. Periksa kembali alamat yang Anda buka.'
      : 'Gagal memuat halaman. Coba muat ulang sebentar lagi.';

  return `<!doctype html>
<html lang="id">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>${heading} — Connect Admin</title>
  </head>
  <body style="font-family: system-ui, sans-serif; margin: 4rem auto; max-width: 32rem; line-height: 1.6">
    <h1 style="font-size: 1.25rem">${heading}</h1>
    <p>${message}</p>
    <p><a href="/dashboard">Kembali ke ringkasan</a></p>
  </body>
</html>`;
}
