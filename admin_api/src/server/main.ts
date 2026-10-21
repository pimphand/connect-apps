import { createReadStream, statSync } from 'node:fs';
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { extname, join, resolve, sep } from 'node:path';

import { closeDatabase } from '@/db/client';
import { logger } from '@/lib/logging';
import { authorizeChannel } from '@/realtime/channel-route';
import { runOfferScheduler } from '@/server/offer-scheduler.service';

/**
 * Entry runtime untuk VPS — pengganti `wrangler dev`/Cloudflare Worker.
 *
 * Dua listener dalam satu proses Node:
 *
 *   1. **HTTP aplikasi** — handler Astro (adapter `@astrojs/node`, mode `middleware`)
 *      dipasang di server HTTP ini, ditambah penyajian aset `dist/client`. Port ini
 *      hanya di-publish ke loopback host; Nginx yang menjadi pintu masuk publik dan
 *      mengakhiri TLS (lihat `docker/nginx.conf.example`), jadi `TRUST_PROXY` aktif
 *      secara bawaan dan `x-forwarded-proto: https` dipercaya (lihat di bawah).
 *   2. **HTTP internal** (`INTERNAL_HOST`/`INTERNAL_PORT`, tidak dipublikasikan compose) —
 *      satu endpoint: `POST /internal/channel/authorize`. Gateway WebSocket Go memanggilnya
 *      untuk memverifikasi tiket + kepemilikan order **sebelum** menerima upgrade, sehingga
 *      aturan akses tetap satu sumber (Node), bukan salinan di dua bahasa. Wajib memakai
 *      header `x-internal-token` (`WS_INTERNAL_TOKEN`).
 *
 * Koneksi WebSocket sendiri dipegang container `ws_gateway` (Go). Penjadwal tawaran tetap
 * di sini: timer per order ada di `realtime/publish.ts`, dan `runOfferScheduler` berjalan
 * tiap menit (pengganti Cron Trigger).
 *
 * Migrasi database **tidak** dikerjakan di sini: itu tugas `docker/entrypoint.sh`
 * sebelum proses ini dijalankan.
 */

const PORT = Number(process.env.PORT ?? 8787);
const HOST = process.env.HOST ?? '0.0.0.0';

const INTERNAL_PORT = Number(process.env.INTERNAL_PORT ?? 8788);
const INTERNAL_HOST = process.env.INTERNAL_HOST ?? '127.0.0.1';
const INTERNAL_TOKEN = process.env.WS_INTERNAL_TOKEN?.trim() ?? '';

/** Astro (mode middleware) tidak melayani aset statis sendiri — server ini yang melayani. */
const CLIENT_DIR = resolve('dist/client');

const CRON_ENABLED = (process.env.AUTO_CRON ?? 'true') !== 'false';
const CRON_INTERVAL_MS = 60_000;

/**
 * Nginx di host mengakhiri TLS lalu meneruskan `x-forwarded-proto: https`.
 *
 * Adapter `@astrojs/node` menentukan protokol request hanya dari `req.socket.encrypted`
 * (bukan header proxy), jadi tanpa penyesuaian ini semua request dari Nginx dianggap
 * `http://…`. Akibatnya: cek same-origin menolak POST dashboard dengan `403`, cookie
 * pesan sekali-tampil (flash) tidak memakai `Secure`, dan URL tiket kanal memakai
 * `ws://` bukan `wss://`.
 *
 * Aman karena port 8787 hanya di-publish ke loopback host (lihat docker-compose.yml),
 * sehingga satu-satunya pengirim header ini adalah reverse proxy di mesin yang sama.
 * Set `TRUST_PROXY=false` kalau server dibuka langsung tanpa reverse proxy.
 */
const TRUST_PROXY = (process.env.TRUST_PROXY ?? 'true') !== 'false';

function applyForwardedProto(req: IncomingMessage): void {
  if (!TRUST_PROXY) return;

  const header = req.headers['x-forwarded-proto'];
  const forwarded = (Array.isArray(header) ? header[0] : header)?.split(',')[0]?.trim().toLowerCase();
  if (forwarded !== 'https') return;

  // Nilai inilah yang dibaca `createRequestFromNodeRequest()` milik Astro.
  const socket = req.socket as IncomingMessage['socket'] & { encrypted?: boolean };
  socket.encrypted = true;
}

const MAX_INTERNAL_BODY_BYTES = 16 * 1024;

interface AstroNodeHandler {
  (req: IncomingMessage, res: ServerResponse, next?: (error?: unknown) => void): void;
}

// `dist/server/entry.mjs` baru ada setelah `astro build`; diimpor dinamis supaya
// pemeriksa tipe tidak membutuhkan hasil build saat `astro check`.
const astroEntry = (await import(new URL('../../dist/server/entry.mjs', import.meta.url).href)) as {
  handler: AstroNodeHandler;
};
const handler = astroEntry.handler;

/* --------------------------------- aset statis -------------------------------- */

const MIME_TYPES: Record<string, string> = {
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.map': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.avif': 'image/avif',
  '.gif': 'image/gif',
  '.ico': 'image/x-icon',
  '.txt': 'text/plain; charset=utf-8',
  '.xml': 'application/xml; charset=utf-8',
  '.webmanifest': 'application/manifest+json',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
};

/** Mengembalikan `true` kalau request sudah dijawab dari `dist/client`. */
function serveStatic(req: IncomingMessage, res: ServerResponse): boolean {
  if (req.method !== 'GET' && req.method !== 'HEAD') return false;

  const url = new URL(req.url ?? '/', 'http://localhost');
  let pathname: string;
  try {
    pathname = decodeURIComponent(url.pathname);
  } catch {
    return false;
  }

  if (pathname.endsWith('/')) return false;

  const target = resolve(join(CLIENT_DIR, pathname));
  // Batas direktori: nama berkas dari URL tidak boleh keluar dari dist/client.
  if (!target.startsWith(CLIENT_DIR + sep)) return false;

  // `public/adminer.php` ikut tersalin ke `dist/client`, tetapi server Node bukan
  // pengeksekusi PHP: melayaninya berarti membocorkan isi skrip apa adanya, dan
  // meneruskannya ke Astro hanya menghasilkan `500`. Jawab `404` di sini supaya
  // jalur yang salah gagal dengan jelas. Halaman Adminer hanya boleh masuk lewat
  // Nginx → php-fpm (docker/nginx.conf.example).
  if (extname(target).toLowerCase() === '.php') {
    res.writeHead(404, { 'content-type': 'text/plain; charset=utf-8' });
    res.end('Not Found');
    return true;
  }

  const info = statSync(target, { throwIfNoEntry: false });
  if (!info?.isFile()) return false;

  // Aset ber-hash (`/_astro/*`) isinya tidak pernah berubah, jadi boleh dicache selamanya.
  const immutable = pathname.startsWith('/_astro/');

  res.writeHead(200, {
    'content-type': MIME_TYPES[extname(target).toLowerCase()] ?? 'application/octet-stream',
    'content-length': String(info.size),
    'cache-control': immutable
      ? 'public, max-age=31536000, immutable'
      : 'public, max-age=0, must-revalidate',
    'x-content-type-options': 'nosniff',
  });

  if (req.method === 'HEAD') {
    res.end();
    return true;
  }

  createReadStream(target).pipe(res);
  return true;
}

/* ---------------------------- API internal (gateway) --------------------------- */

function sendJson(res: ServerResponse, status: number, body: unknown): void {
  const payload = JSON.stringify(body);
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'content-length': String(Buffer.byteLength(payload)),
    'cache-control': 'no-store',
  });
  res.end(payload);
}

async function readJsonBody(req: IncomingMessage): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  let size = 0;

  for await (const chunk of req) {
    const buffer = chunk as Buffer;
    size += buffer.length;
    if (size > MAX_INTERNAL_BODY_BYTES) throw new Error('BODY_TOO_LARGE');
    chunks.push(buffer);
  }

  const parsed = JSON.parse(Buffer.concat(chunks).toString('utf8')) as unknown;
  if (typeof parsed !== 'object' || parsed === null) throw new Error('INVALID_BODY');

  return parsed as Record<string, unknown>;
}

function pickString(source: Record<string, unknown>, key: string): string | null {
  const value = source[key];
  return typeof value === 'string' && value.length > 0 ? value : null;
}

/**
 * `POST /internal/channel/authorize`
 *
 * Body: `{ path, ticket, origin?, host? }` — dikirim gateway Go setelah klien meminta
 * upgrade. Balasan `200 { ok: true, kind, key, role }` atau status penolakan yang sama
 * seperti yang dulu dikembalikan server WebSocket (`401`, `403`, `404`, `426`).
 */
async function handleInternalRequest(req: IncomingMessage, res: ServerResponse): Promise<void> {
  if (INTERNAL_TOKEN.length === 0) {
    sendJson(res, 503, {
      error: { code: 'INTERNAL_API_DISABLED', message: 'WS_INTERNAL_TOKEN belum dikonfigurasi.' },
    });
    return;
  }

  if (req.headers['x-internal-token'] !== INTERNAL_TOKEN) {
    sendJson(res, 401, {
      error: { code: 'INTERNAL_TOKEN_INVALID', message: 'Token internal tidak valid.' },
    });
    return;
  }

  const url = new URL(req.url ?? '/', 'http://internal');

  if (req.method === 'GET' && url.pathname === '/internal/health') {
    sendJson(res, 200, { status: 'ok' });
    return;
  }

  if (req.method !== 'POST' || url.pathname !== '/internal/channel/authorize') {
    sendJson(res, 404, {
      error: { code: 'NOT_FOUND', message: 'Endpoint internal tidak dikenal.' },
    });
    return;
  }

  let body: Record<string, unknown>;
  try {
    body = await readJsonBody(req);
  } catch {
    sendJson(res, 400, {
      error: { code: 'INVALID_BODY', message: 'Body JSON tidak valid atau terlalu besar.' },
    });
    return;
  }

  const path = pickString(body, 'path');
  const ticket = pickString(body, 'ticket') ?? '';

  if (!path || !path.startsWith('/')) {
    sendJson(res, 400, {
      error: { code: 'INVALID_PATH', message: 'Path kanal tidak valid.' },
    });
    return;
  }

  // URL internal direkonstruksi dari path + host gateway: `authorizeChannel` memakainya
  // untuk memeriksa origin (host sendiri vs allowlist).
  const host = pickString(body, 'host') ?? 'localhost';
  const target = new URL(path, `http://${host}`);
  if (ticket) target.searchParams.set('ticket', ticket);

  const headers = new Headers({ upgrade: 'websocket' });
  const origin = pickString(body, 'origin');
  if (origin) headers.set('origin', origin);

  const authorization = await authorizeChannel(new Request(target, { method: 'GET', headers }));

  if (!authorization.ok) {
    sendJson(res, authorization.status, {
      error: { code: authorization.code, message: authorization.message },
    });
    return;
  }

  sendJson(res, 200, {
    ok: true,
    kind: authorization.kind,
    key: authorization.key,
    role: authorization.claims.role,
  });
}

const server = createServer((req, res) => {
  applyForwardedProto(req);

  if (serveStatic(req, res)) return;

  handler(req, res, (error?: unknown) => {
    if (error) {
      logger.error('astro_handler_failed', {
        route: req.url ?? '/',
        error: error instanceof Error ? error.message : String(error),
      });
    }

    if (res.headersSent) {
      res.end();
      return;
    }

    res.writeHead(500, {
      'content-type': 'text/plain; charset=utf-8',
      'cache-control': 'no-store',
    });
    res.end('Internal Server Error');
  });
});

const internalServer = createServer((req, res) => {
  void handleInternalRequest(req, res).catch((error: unknown) => {
    logger.error('internal_api_failed', {
      route: req.url ?? '/',
      error: error instanceof Error ? error.message : String(error),
    });

    if (!res.headersSent) {
      sendJson(res, 500, {
        error: { code: 'INTERNAL_ERROR', message: 'Kesalahan internal.' },
      });
    } else {
      res.end();
    }
  });
});

/* -------------------------------- penjadwal --------------------------------- */

let cronTimer: NodeJS.Timeout | null = null;

function startOfferScheduler(): void {
  if (!CRON_ENABLED) {
    console.log('==> Penjadwal tawaran nonaktif (AUTO_CRON=false)');
    return;
  }

  const tick = (): void => {
    void runOfferScheduler()
      .then((result) => {
        if (result.expired === 0 && result.advanced === 0 && result.broadcast === 0) return;
        logger.info('offer_scheduler_tick', result);
      })
      .catch((error: unknown) => {
        logger.warn('offer_scheduler_failed', {
          error: error instanceof Error ? error.message : String(error),
        });
      });
  };

  // Jeda awal memberi waktu database & migration selesai; sesudahnya tiap menit.
  setTimeout(tick, 10_000).unref();
  cronTimer = setInterval(tick, CRON_INTERVAL_MS);
  cronTimer.unref();

  console.log('==> Penjadwal tawaran aktif (tiap 60 detik)');
}

/* -------------------------------- lifecycle --------------------------------- */

let shuttingDown = false;

async function shutdown(signal: string): Promise<void> {
  if (shuttingDown) return;
  shuttingDown = true;

  console.log(`==> ${signal}: menghentikan server...`);

  if (cronTimer) clearInterval(cronTimer);

  server.close();
  internalServer.close();
  await closeDatabase().catch(() => undefined);

  process.exit(0);
}

process.on('SIGTERM', () => void shutdown('SIGTERM'));
process.on('SIGINT', () => void shutdown('SIGINT'));

server.listen(PORT, HOST, () => {
  console.log(`==> Connect Admin API siap di http://${HOST}:${PORT}`);
  startOfferScheduler();
});

internalServer.listen(INTERNAL_PORT, INTERNAL_HOST, () => {
  if (INTERNAL_TOKEN.length === 0) {
    console.warn('==> API internal aktif tanpa token — otorisasi kanal akan menolak semua');
  }
  console.log(`==> API internal gateway di http://${INTERNAL_HOST}:${INTERNAL_PORT}`);
});
