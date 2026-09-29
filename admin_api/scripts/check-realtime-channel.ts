#!/usr/bin/env bun
/**
 * Verifikasi kanal realtime (WebSocket + Durable Object) — lihat docs/realtime_channel.md.
 *
 * Yang diuji:
 *   1. tiket kanal hanya keluar untuk pemilik order (penumpang/driver yang ditugaskan);
 *   2. penumpang tersambung, menerima `ready` lalu menjawab `ping` dengan `pong`;
 *   3. `POST /driver/location` langsung mendorong event `driver.location` (progres ikon motor);
 *   4. transisi status (accept, tombol "sudah sampai") mendorong `order.status` seketika;
 *   5. driver juga bisa menyimak kanal yang sama (dua aplikasi, satu siaran);
 *   6. jalur gagal: tanpa tiket → gagal sambung, order orang lain → 404, non-upgrade → 426.
 *
 * Pemakaian:
 *   BASE_URL=https://connect-admin.faisaldwiki69.workers.dev bun run scripts/check-realtime-channel.ts
 *
 * Script membuat satu order percobaan dan menyelesaikannya di akhir.
 */

import type { ChannelEvent } from '../src/types/realtime';

const BASE_URL = process.env.BASE_URL ?? 'https://connect-admin.faisaldwiki69.workers.dev';
const CUSTOMER_EMAIL = process.env.CUSTOMER_EMAIL ?? 'ayu@example.com';
const OTHER_CUSTOMER_EMAIL = process.env.OTHER_CUSTOMER_EMAIL ?? 'dimas@example.com';
const PASSWORD = process.env.CUSTOMER_PASSWORD ?? 'Connect#2026';
const DRIVER_PHONE = process.env.DRIVER_PHONE ?? '081298765401';

const PICKUP = { lat: -8.593581, lng: 116.154842, address: 'Titik jemput uji realtime' };
const DROP = { lat: -8.597485, lng: 116.216812, address: 'Tujuan uji realtime' };

let failures = 0;

function say(title: string): void {
  console.log(`\n\u001b[1m== ${title}\u001b[0m`);
}

function pass(message: string): void {
  console.log(`  \u001b[32mPASS\u001b[0m ${message}`);
}

function fail(message: string): void {
  failures += 1;
  console.error(`  \u001b[31mFAIL\u001b[0m ${message}`);
}

function check(message: string, condition: boolean): void {
  if (condition) pass(message);
  else fail(message);
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

interface ApiResult<T> {
  status: number;
  body: T;
}

async function api<T>(
  method: 'GET' | 'POST',
  path: string,
  options: { token?: string; body?: unknown; headers?: Record<string, string> } = {},
): Promise<ApiResult<T>> {
  const response = await fetch(`${BASE_URL}${path}`, {
    method,
    headers: {
      ...(options.token ? { Authorization: `Bearer ${options.token}` } : {}),
      ...(options.body ? { 'content-type': 'application/json' } : {}),
      ...options.headers,
    },
    body: options.body ? JSON.stringify(options.body) : undefined,
  });

  const text = await response.text();

  return { status: response.status, body: (text ? JSON.parse(text) : {}) as T };
}

interface LoginData {
  access_token: string;
}

interface TicketData {
  url: string;
  ticket: string;
  expires_in_seconds: number;
  heartbeat_seconds: number;
  protocol_version: number;
}

interface OrderData {
  id: string;
  status: string;
}

/** Klien kanal: mengumpulkan event dan menunggu event tertentu. */
class ChannelClient {
  private readonly events: ChannelEvent[] = [];
  private readonly socket: WebSocket;
  private closed = false;
  private closeCode: number | null = null;

  constructor(url: string, ticket: string | null) {
    const target = new URL(url);
    if (ticket) target.searchParams.set('ticket', ticket);

    this.socket = new WebSocket(target.toString());
    this.socket.onmessage = (event) => {
      this.events.push(JSON.parse(String(event.data)) as ChannelEvent);
    };
    this.socket.onclose = (event) => {
      this.closed = true;
      this.closeCode = event.code;
    };
  }

  async waitFor<T extends ChannelEvent>(
    predicate: (event: ChannelEvent) => boolean,
    timeoutMs = 6_000,
  ): Promise<T | null> {
    const deadline = Date.now() + timeoutMs;

    while (Date.now() < deadline) {
      const match = this.events.find(predicate);
      if (match) return match as T;

      await sleep(50);
    }

    return null;
  }

  async waitUntilClosed(timeoutMs = 6_000): Promise<number | null> {
    const deadline = Date.now() + timeoutMs;

    while (Date.now() < deadline) {
      if (this.closed) return this.closeCode;
      await sleep(50);
    }

    return null;
  }

  send(message: unknown): void {
    this.socket.send(JSON.stringify(message));
  }

  close(): void {
    try {
      this.socket.close();
    } catch {
      // sudah tertutup
    }
  }
}

async function main(): Promise<void> {
  say('1. Login & siapkan order uji');
  const customer = await api<{ data: LoginData }>('POST', '/api/v1/auth/login', {
    body: { email: CUSTOMER_EMAIL, password: PASSWORD },
  });
  const other = await api<{ data: LoginData }>('POST', '/api/v1/auth/login', {
    body: { email: OTHER_CUSTOMER_EMAIL, password: PASSWORD },
  });
  const driver = await api<{ data: LoginData }>('POST', '/api/v1/driver/auth/login', {
    body: { phone: DRIVER_PHONE, password: PASSWORD },
  });

  check('login penumpang', customer.status === 200);
  check('login driver', driver.status === 200);

  const customerToken = customer.body.data.access_token;
  const driverToken = driver.body.data.access_token;

  const created = await api<{ data: OrderData }>('POST', '/api/v1/orders', {
    token: customerToken,
    headers: { 'Idempotency-Key': `realtime-check-${Date.now()}-${Math.random()}` },
    body: {
      service_type: 'motor',
      payment_method: 'cash',
      pickup: PICKUP,
      drop: DROP,
    },
  });

  let orderId: string;

  if (created.status === 201) {
    orderId = created.body.data.id;
    pass(`order dibuat: ${orderId}`);
  } else {
    const pending = await api<{ data: OrderData[] }>('GET', '/api/v1/orders?limit=10', { token: customerToken });
    const candidate = pending.body.data.find((item) => item.status === 'pending' || item.status === 'searching_driver');

    if (!candidate) {
      fail(`tidak bisa membuat order (HTTP ${created.status}) dan tidak ada order pending; selesaikan order aktif dulu`);
      process.exit(1);
    }

    orderId = candidate.id;
    pass(`memakai order pending yang ada: ${orderId}`);
  }

  say('2. Tiket kanal & batas akses');
  const ticketForOther = await api<{ error: { code: string } }>('POST', `/api/v1/orders/${orderId}/channel-ticket`, {
    token: other.body.data.access_token,
  });
  check(`penumpang lain ditolak (HTTP ${ticketForOther.status})`, ticketForOther.status === 404);

  const ticketForUnassignedDriver = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${orderId}/channel-ticket`,
    { token: driverToken },
  );
  check(`driver belum ditugaskan ditolak (HTTP ${ticketForUnassignedDriver.status})`, ticketForUnassignedDriver.status === 404);

  const anonymousTicket = await api<{ error: { code: string } }>('POST', `/api/v1/orders/${orderId}/channel-ticket`);
  check(`tanpa token ditolak (HTTP ${anonymousTicket.status})`, anonymousTicket.status === 401);

  const plainGet = await api<{ error: { code: string } }>('GET', `/api/v1/orders/${orderId}/channel?ticket=x`);
  check(`GET tanpa upgrade → 426 (dapat ${plainGet.status} ${plainGet.body?.error?.code ?? ''})`, plainGet.status === 426);

  const ticket = await api<{ data: TicketData }>('POST', `/api/v1/orders/${orderId}/channel-ticket`, {
    token: customerToken,
  });
  check('tiket kanal diterbitkan untuk penumpang', ticket.status === 200);
  check(`URL kanal memakai wss (${ticket.body.data.url})`, ticket.body.data.url.startsWith('wss://'));
  check('tiket berumur pendek (60 dtk)', ticket.body.data.expires_in_seconds === 60);

  const channelUrl = ticket.body.data.url;

  const withoutTicket = new ChannelClient(channelUrl, null);
  const closedWithoutTicket = await withoutTicket.waitUntilClosed(8_000);
  check(`tanpa tiket tidak terhubung (kode ${closedWithoutTicket})`, closedWithoutTicket !== null && closedWithoutTicket !== 1000);
  withoutTicket.close();

  const invalidTicket = new ChannelClient(channelUrl, 'tiket-palsu');
  const closedWithBadTicket = await invalidTicket.waitUntilClosed(8_000);
  check(`tiket palsu ditolak (kode ${closedWithBadTicket})`, closedWithBadTicket !== null && closedWithBadTicket !== 1000);
  invalidTicket.close();

  say('3. Penumpang tersambung + heartbeat');
  const customerChannel = new ChannelClient(channelUrl, ticket.body.data.ticket);
  const ready = await customerChannel.waitFor((event) => event.type === 'ready');

  check('menerima event `ready`', ready !== null);
  check(
    `ready memuat peran & protokol (role=${ready?.type === 'ready' ? ready.role : '-'}, v${
      ready?.type === 'ready' ? ready.protocol_version : '-'
    })`,
    ready?.type === 'ready' && ready.role === 'customer' && ready.protocol_version >= 1,
  );

  customerChannel.send({ type: 'ping' });
  const pong = await customerChannel.waitFor((event) => event.type === 'pong', 5_000);
  check('ping dijawab `pong`', pong !== null);

  say('4. Posisi driver sebelum ACC tidak disiarkan');
  const startLat = PICKUP.lat - 0.01;
  const startLng = PICKUP.lng - 0.01;

  const locationResponse = await api('POST', '/api/v1/driver/location', {
    token: driverToken,
    body: { lat: startLat, lng: startLng },
  });
  check('kirim lokasi driver', locationResponse.status === 204);

  // Sebelum ACC driver belum terikat ke order ini; menyiarkan posisinya ke penumpang
  // justru salah (penumpang belum punya driver). Ini bukan kegagalan, tapi kontrak.
  const prematureEvent = await customerChannel.waitFor((event) => event.type === 'driver.location', 1_500);
  check('tidak ada event lokasi sebelum ACC', prematureEvent === null);

  const pendingBeforeAccept = await api<{ data: { status: string } }>('GET', `/api/v1/orders/${orderId}/track`, {
    token: customerToken,
  });
  check('track masih `pending` sebelum ACC', pendingBeforeAccept.body.data.status === 'pending');

  say('5. Transisi status terdorong lewat kanal');
  const accept = await api('POST', `/api/v1/orders/${orderId}/accept`, { token: driverToken });
  check('driver menerima order', accept.status === 200);

  const assignedEvent = await customerChannel.waitFor(
    (event) => event.type === 'order.status' && event.status === 'driver_assigned',
    8_000,
  );
  check('penumpang menerima `order.status: driver_assigned`', assignedEvent !== null);

  const driverTicket = await api<{ data: TicketData }>('POST', `/api/v1/orders/${orderId}/channel-ticket`, {
    token: driverToken,
  });
  check('driver yang ditugaskan boleh minta tiket', driverTicket.status === 200);

  const driverChannel = new ChannelClient(channelUrl, driverTicket.status === 200 ? driverTicket.body.data.ticket : null);
  const driverReady = await driverChannel.waitFor((event) => event.type === 'ready', 8_000);
  check('kanal driver tersambung', driverReady !== null);

  // Driver bergerak di rute penjemputan (bukan melompat ke tujuan) supaya angka
  // progresnya masuk akal.
  const onTheWayToPickup = {
    lat: startLat + (PICKUP.lat - startLat) * 0.6,
    lng: startLng + (PICKUP.lng - startLng) * 0.6,
  };
  await api('POST', '/api/v1/driver/location', { token: driverToken, body: onTheWayToPickup });

  const driverSeesLocation = await driverChannel.waitFor(
    (event) => event.type === 'driver.location' && event.driver_location.lat === onTheWayToPickup.lat,
    8_000,
  );
  check('driver juga menerima event yang sama', driverSeesLocation !== null);

  if (driverSeesLocation?.type === 'driver.location') {
    pass(
      `status=${driverSeesLocation.status} leg=${driverSeesLocation.route?.leg ?? '-'} progress=${
        driverSeesLocation.progress
          ? `${driverSeesLocation.progress.traveled_meters}m/${driverSeesLocation.route?.distance_meters ?? '?'}m (${Math.round(
              driverSeesLocation.progress.ratio * 100,
            )}%)`
          : '-'
      }`,
    );
  }

  const customerSeesSame = await customerChannel.waitFor(
    (event) => event.type === 'driver.location' && event.driver_location.lat === onTheWayToPickup.lat,
    8_000,
  );
  check('penumpang menerima event lokasi yang sama', customerSeesSame !== null);
  check(
    'saat penjemputan leg event adalah `pickup`',
    customerSeesSame?.type === 'driver.location' && customerSeesSame.route?.leg === 'pickup',
  );

  const completedPickup = await api('POST', `/api/v1/orders/${orderId}/pickup-complete`, { token: driverToken });
  check('tombol "sudah sampai"', completedPickup.status === 200);

  const tripEvent = await customerChannel.waitFor(
    (event) => event.type === 'order.status' && event.status === 'trip_started',
    8_000,
  );
  check('penumpang menerima `order.status: trip_started`', tripEvent !== null);

  await api('POST', '/api/v1/driver/location', {
    token: driverToken,
    body: { lat: PICKUP.lat + (DROP.lat - PICKUP.lat) * 0.5, lng: PICKUP.lng + (DROP.lng - PICKUP.lng) * 0.5 },
  });

  const tripProgress = await customerChannel.waitFor(
    (event) => event.type === 'driver.location' && event.route?.leg === 'trip',
    8_000,
  );

  check('event pengantaran memakai leg `trip`', tripProgress !== null);
  if (tripProgress?.type === 'driver.location' && tripProgress.progress && tripProgress.route) {
    const { remaining_meters, ratio } = tripProgress.progress;
    check(
      `progres masuk akal (ratio=${ratio.toFixed(2)}, sisa ${remaining_meters}m dari ${tripProgress.route.distance_meters}m)`,
      ratio > 0.2 && ratio < 1 && remaining_meters < tripProgress.route.distance_meters,
    );
  }

  say('6. Beres-beres');
  const completed = await api('POST', `/api/v1/orders/${orderId}/complete`, { token: driverToken });
  check('order ditutup', completed.status === 200);

  const completedEvent = await customerChannel.waitFor(
    (event) => event.type === 'order.status' && event.status === 'completed',
    8_000,
  );
  check('penumpang menerima `order.status: completed`', completedEvent !== null);

  customerChannel.close();
  driverChannel.close();

  const afterClose = await driverChannel.waitUntilClosed(8_000);
  check(`socket ditutup bersih (kode ${afterClose})`, afterClose !== null);

  if (failures > 0) {
    console.error(`\n\u001b[31m${failures} pemeriksaan gagal.\u001b[0m`);
    process.exit(1);
  }

  console.log('\n\u001b[32mSemua pemeriksaan kanal realtime lolos.\u001b[0m');
}

await main();
