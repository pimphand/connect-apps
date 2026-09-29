#!/usr/bin/env bun
/**
 * Verifikasi kebijakan CORS untuk klien web — lihat src/lib/http/cors.ts.
 *
 * Yang diuji (terhadap worker yang sedang jalan, tanpa menulis data):
 *   1. preflight dari origin yang diizinkan (localhost) dijawab 204 lengkap;
 *   2. preflight dari origin asing **tidak** membawa header CORS;
 *   3. request sungguhan (POST login) dari origin yang diizinkan membawa ACAO;
 *   4. POST dari origin asing tetap ditolak 403 (proteksi CSRF tidak bocor);
 *   5. kanal WebSocket menolak handshake dari origin asing, dan menerima localhost.
 *
 * Pemakaian:
 *   BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-cors.ts
 */

const BASE_URL = process.env.BASE_URL ?? 'https://connect-admin.faisaldwiki69.workers.dev';
const CUSTOMER_EMAIL = process.env.CUSTOMER_EMAIL ?? 'ayu@example.com';
const PASSWORD = process.env.CUSTOMER_PASSWORD ?? 'Connect#2026';

/** Origin browser yang diizinkan: port acak `flutter run -d chrome`. */
const ALLOWED_ORIGIN = process.env.ALLOWED_ORIGIN ?? 'http://localhost:8080';
const FOREIGN_ORIGIN = 'https://jahat.example.com';

let failures = 0;

function say(title: string): void {
  console.log(`\n\u001b[1m== ${title}\u001b[0m`);
}

function check(message: string, condition: boolean): void {
  if (condition) console.log(`  \u001b[32mPASS\u001b[0m ${message}`);
  else {
    failures += 1;
    console.error(`  \u001b[31mFAIL\u001b[0m ${message}`);
  }
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function preflight(origin: string): Promise<Response> {
  return fetch(`${BASE_URL}/api/v1/orders`, {
    method: 'OPTIONS',
    headers: {
      Origin: origin,
      'Access-Control-Request-Method': 'POST',
      'Access-Control-Request-Headers': 'authorization,content-type,idempotency-key',
    },
  });
}

async function main(): Promise<void> {
  say('1. Preflight dari origin yang diizinkan');
  const allowed = await preflight(ALLOWED_ORIGIN);
  const allowOrigin = allowed.headers.get('access-control-allow-origin');
  const allowHeaders = allowed.headers.get('access-control-allow-headers') ?? '';
  const allowMethods = allowed.headers.get('access-control-allow-methods') ?? '';

  check(`dijawab 204 (dapat ${allowed.status})`, allowed.status === 204);
  check(
    `Access-Control-Allow-Origin memantulkan origin (${allowOrigin})`,
    allowOrigin === ALLOWED_ORIGIN,
  );
  check('metode POST diizinkan', allowMethods.includes('POST'));
  check('header Authorization diizinkan', allowHeaders.toLowerCase().includes('authorization'));
  check('header Idempotency-Key diizinkan', allowHeaders.toLowerCase().includes('idempotency-key'));
  check('header tiket kanal diizinkan', allowHeaders.toLowerCase().includes('x-channel-ticket'));
  check(
    'Vary: Origin dikirim (cache aman per origin)',
    (allowed.headers.get('vary') ?? '').toLowerCase().includes('origin'),
  );
  check('Access-Control-Max-Age dikirim', allowed.headers.has('access-control-max-age'));
  check('tidak memakai wildcard', allowOrigin !== '*');

  say('2. Preflight dari origin asing');
  const foreign = await preflight(FOREIGN_ORIGIN);
  check(
    'tidak ada Access-Control-Allow-Origin',
    foreign.headers.get('access-control-allow-origin') === null,
  );

  say('3. Request sungguhan dari origin yang diizinkan');
  const login = await fetch(`${BASE_URL}/api/v1/auth/login`, {
    method: 'POST',
    headers: { Origin: ALLOWED_ORIGIN, 'content-type': 'application/json' },
    body: JSON.stringify({ email: CUSTOMER_EMAIL, password: PASSWORD }),
  });
  check(`login berhasil (HTTP ${login.status})`, login.status === 200);
  check(
    'respons membawa Access-Control-Allow-Origin',
    login.headers.get('access-control-allow-origin') === ALLOWED_ORIGIN,
  );
  check(
    'respons membawa Vary: Origin',
    (login.headers.get('vary') ?? '').toLowerCase().includes('origin'),
  );
  check(
    'request-id bisa dibaca klien web',
    (login.headers.get('access-control-expose-headers') ?? '').includes('x-request-id'),
  );

  const session = (await login.json()) as { data: { access_token: string } };
  const token = session.data.access_token;

  say('4. CSRF tetap terlindungi untuk origin asing');
  const forged = await fetch(`${BASE_URL}/api/v1/auth/login`, {
    method: 'POST',
    headers: { Origin: FOREIGN_ORIGIN, 'content-type': 'application/json' },
    body: JSON.stringify({ email: CUSTOMER_EMAIL, password: PASSWORD }),
  });
  check(`POST lintas origin ditolak 403 (dapat ${forged.status})`, forged.status === 403);

  say('5. Kanal WebSocket & origin');
  const history = await fetch(`${BASE_URL}/api/v1/orders?limit=10`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const orders = (await history.json()) as { data: { id: string; status: string }[] };
  const order =
    orders.data.find((item) => item.status !== 'completed' && item.status !== 'cancelled') ??
    orders.data[0];

  if (!order) {
    console.log('  \u001b[33mSKIP\u001b[0m tidak ada order untuk diuji kanalnya');
  } else {
    const ticket = await fetch(`${BASE_URL}/api/v1/orders/${order.id}/channel-ticket`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
    });

    check(`tiket kanal terbit (HTTP ${ticket.status})`, ticket.status === 200);
    const ticketBody = (await ticket.json()) as { data: { url: string; ticket: string } };
    const channelUrl = `${ticketBody.data.url}?ticket=${encodeURIComponent(ticketBody.data.ticket)}`;

    check(
      `kanal menolak origin asing (${await probeChannel(channelUrl, FOREIGN_ORIGIN)})`,
      (await probeChannel(channelUrl, FOREIGN_ORIGIN)) === 'rejected',
    );
    check(
      `kanal menerima origin ${ALLOWED_ORIGIN}`,
      (await probeChannel(channelUrl, ALLOWED_ORIGIN)) === 'connected',
    );
  }

  console.log('');
  if (failures === 0) {
    console.log('\u001b[32mSemua pemeriksaan CORS lulus.\u001b[0m');
  } else {
    console.error(`\u001b[31m${failures} pemeriksaan gagal.\u001b[0m`);
    process.exit(1);
  }
}

/**
 * Menyambung ke kanal dengan `Origin` tertentu.
 * `connected` = handshake diterima (menerima `ready`), `rejected` = ditolak.
 *
 * Bun mengizinkan header tambahan pada WebSocket (perilaku non-standar yang
 * diperlukan untuk meniru browser, karena browser selalu mengirim `Origin`).
 */
async function probeChannel(url: string, origin: string): Promise<'connected' | 'rejected'> {
  type BunWebSocketOptions = { headers?: Record<string, string> };
  const Socket = WebSocket as unknown as new (
    target: string,
    options?: BunWebSocketOptions,
  ) => WebSocket;

  return new Promise((resolve) => {
    let settled = false;
    const socket = new Socket(url, { headers: { Origin: origin } });

    const finish = (result: 'connected' | 'rejected') => {
      if (settled) return;
      settled = true;
      try {
        socket.close();
      } catch {
        // sudah tertutup
      }
      resolve(result);
    };

    socket.onmessage = (event) => {
      const payload = JSON.parse(String(event.data)) as { type?: string };
      if (payload.type === 'ready') finish('connected');
    };
    socket.onclose = () => finish('rejected');
    socket.onerror = () => finish('rejected');

    void sleep(5_000).then(() => finish('rejected'));
  });
}

// Penanda modul: skrip ini memakai `await` di top level (Bun) tetapi tidak
// mengimpor apa pun, tanpa ini TypeScript menganggapnya skrip biasa.
export {};

await main();
