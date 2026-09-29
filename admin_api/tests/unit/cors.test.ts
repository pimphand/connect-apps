import { describe, expect, it } from 'vitest';

import {
  allowedCorsOrigin,
  configuredOrigins,
  corsHeaders,
  corsPreflightResponse,
  isCorsPreflight,
  isLocalDevelopmentOrigin,
  isSameHostOrigin,
} from '@/lib/http/cors';

/**
 * CORS menentukan aplikasi web (Flutter Web) boleh memanggil `/api/v1/*` atau tidak.
 * Dua hal yang harus tetap benar: origin terdaftar/localhost lolos, dan origin asing
 * tidak pernah mendapat header CORS.
 */
describe('allowedCorsOrigin', () => {
  it('menolak request tanpa Origin (klien native tetap memakai jalur non-CORS)', () => {
    expect(allowedCorsOrigin(null)).toBeNull();
    expect(allowedCorsOrigin('')).toBeNull();
    expect(allowedCorsOrigin('   ')).toBeNull();
  });

  it('mengizinkan localhost/127.0.0.1/::1 di port apa pun', () => {
    expect(allowedCorsOrigin('http://localhost:8080')).toBe('http://localhost:8080');
    expect(allowedCorsOrigin('http://localhost:54321')).toBe('http://localhost:54321');
    expect(allowedCorsOrigin('http://127.0.0.1:1234')).toBe('http://127.0.0.1:1234');
    expect(allowedCorsOrigin('http://[::1]:8080')).toBe('http://[::1]:8080');
    expect(isLocalDevelopmentOrigin('http://localhost')).toBe(true);
  });

  it('tidak menganggap domain mirip localhost sebagai pengembangan lokal', () => {
    expect(isLocalDevelopmentOrigin('http://localhost.evil.com')).toBe(false);
    expect(allowedCorsOrigin('http://localhost.evil.com')).toBeNull();
  });

  it('mengizinkan origin dari CORS_ALLOWED_ORIGINS (tanpa peduli besar-kecil huruf)', () => {
    expect(configuredOrigins()).toContain('https://app.connect.id');
    expect(allowedCorsOrigin('https://app.connect.id')).toBe('https://app.connect.id');
    expect(allowedCorsOrigin('https://STAGING.connect.id')).toBe('https://STAGING.connect.id');
  });

  it('menolak origin yang tidak terdaftar', () => {
    expect(allowedCorsOrigin('https://jahat.example.com')).toBeNull();
    expect(allowedCorsOrigin('https://app.connect.id.evil.com')).toBeNull();
  });
});

describe('isSameHostOrigin', () => {
  const dashboard = 'https://connect-admin.faisaldwiki69.workers.dev';

  it('mengizinkan halaman di host yang sama walau origin-nya tidak terdaftar', () => {
    // Regresi: `/simulasi` meminta tiket (200) lalu gagal menyambung kanal karena guard
    // origin menolak domainnya sendiri — di browser tampak sebagai
    // NS_ERROR_WEBSOCKET_CONNECTION_REFUSED.
    expect(allowedCorsOrigin(dashboard)).toBeNull();
    expect(isSameHostOrigin(`${dashboard}/api/v1/admin/simulation/requests/channel`, dashboard)).toBe(true);
  });

  it('menganggap http dan ws pada host yang sama sebagai host yang sama', () => {
    // Dev: halaman dilayani http://localhost:4321, socket-nya ws://localhost:4321/…
    expect(
      isSameHostOrigin('http://localhost:4321/api/v1/orders/x/channel', 'http://localhost:4321'),
    ).toBe(true);
    expect(
      isSameHostOrigin('ws://localhost:4321/api/v1/orders/x/channel', 'http://localhost:4321'),
    ).toBe(true);
    expect(
      isSameHostOrigin('wss://connect-admin.faisaldwiki69.workers.dev/api/v1/orders/x/channel', dashboard),
    ).toBe(true);
  });

  it('menolak host lain, port lain, dan origin yang tidak bisa diurai', () => {
    expect(isSameHostOrigin(`${dashboard}/api/v1/orders/x/channel`, 'https://jahat.example.com')).toBe(false);
    // Domain yang menempel di belakang host kita bukan host yang sama.
    expect(
      isSameHostOrigin(`${dashboard}/api/v1/orders/x/channel`, 'https://connect-admin.faisaldwiki69.workers.dev.jahat.example'),
    ).toBe(false);
    expect(isSameHostOrigin('http://localhost:4321/api/v1/orders/x/channel', 'http://localhost:9999')).toBe(false);
    expect(isSameHostOrigin(`${dashboard}/api/v1/orders/x/channel`, 'bukan-url')).toBe(false);
    expect(isSameHostOrigin(`${dashboard}/api/v1/orders/x/channel`, '   ')).toBe(false);
  });
});

describe('corsHeaders', () => {
  it('mengembalikan origin asli dan Vary agar cache tidak bocor antar origin', () => {
    const headers = corsHeaders('http://localhost:8080');

    expect(headers['Access-Control-Allow-Origin']).toBe('http://localhost:8080');
    expect(headers['Vary']).toBe('Origin');
    expect(headers['Access-Control-Expose-Headers']).toContain('x-request-id');
  });

  it('tidak pernah memakai wildcard dan tidak mengaktifkan credentials', () => {
    const headers = corsHeaders('https://app.connect.id');

    expect(headers['Access-Control-Allow-Origin']).not.toBe('*');
    expect(headers).not.toHaveProperty('Access-Control-Allow-Credentials');
  });
});

describe('corsPreflightResponse', () => {
  it('menjawab 204 dengan method & header yang dipakai aplikasi', () => {
    const response = corsPreflightResponse('https://app.connect.id');
    const allowHeaders = response.headers.get('Access-Control-Allow-Headers') ?? '';

    expect(response.status).toBe(204);
    expect(response.headers.get('Access-Control-Allow-Origin')).toBe('https://app.connect.id');
    expect(response.headers.get('Access-Control-Allow-Methods')).toContain('POST');
    // Header yang benar-benar dipakai klien Flutter: token, JSON, idempotency, tiket kanal.
    expect(allowHeaders).toContain('authorization');
    expect(allowHeaders).toContain('content-type');
    expect(allowHeaders).toContain('idempotency-key');
    expect(allowHeaders).toContain('x-channel-ticket');
    expect(response.headers.get('Access-Control-Max-Age')).toBe('86400');
  });
});

describe('isCorsPreflight', () => {
  it('hanya true untuk OPTIONS yang menyertakan Access-Control-Request-Method', () => {
    const preflight = new Request('https://api.example.com/api/v1/orders', {
      method: 'OPTIONS',
      headers: { 'access-control-request-method': 'POST' },
    });
    const plainOptions = new Request('https://api.example.com/api/v1/orders', {
      method: 'OPTIONS',
    });

    expect(isCorsPreflight(preflight)).toBe(true);
    expect(isCorsPreflight(plainOptions)).toBe(false);
  });
});
