#!/usr/bin/env bun
/**
 * Verifikasi kanal realtime (WebSocket in-process) — lihat docs/realtime_channel.md.
 *
 * Yang diuji:
 *   1. tiket kanal hanya keluar untuk pemilik order (penumpang/driver yang ditugaskan);
 *   2. penumpang tersambung, menerima `ready` lalu menjawab `ping` dengan `pong`;
 *   3. `POST /driver/location` langsung mendorong event `driver.location` (progres ikon motor);
 *   4. transisi status (accept, tombol "sudah sampai") mendorong `order.status` seketika;
 *   5. driver juga bisa menyimak kanal yang sama (dua aplikasi, satu siaran);
 *   6. **staf dashboard** (tiket lewat sesi cookie, peran `staff`) menyimak kanal yang sama
 *      dan ikut menerima `driver.location` + `order.status` — dipakai halaman /simulasi;
 *   7. **kanal feed** — permintaan baru sampai ke feed staf (`request.available`), tawaran
 *      order sampai ke feed driver yang sedang online di dekatnya (`order.available`), dan
 *      pembatalan menghapus keduanya (`request.removed` / `order.removed`);
 *   8. **chat penumpang ↔ driver** — dua arah, kedua sisi menerima `chat.message` lewat
 *      kanal yang sama, tanda "sudah dibaca" (`chat.read`) sampai ke pengirim, dan
 *      riwayat tetap bisa dibaca setelah perjalanan selesai;
 *   9. jalur gagal: tanpa tiket → gagal sambung, order orang lain → 404, non-upgrade → 426,
 *      tiket feed tanpa sesi/token → 401, chat tanpa driver/tanpa lawan bicara → 409,
 *      dan **guard origin**: origin halaman sendiri diterima, origin asing ditolak.
 *
 * Pemakaian (server lokal / VPS):
 *   BASE_URL=http://localhost:8787 bun run scripts/check-realtime-channel.ts
 *
 * Script membuat dua order percobaan (satu diselesaikan, satu dibatalkan di uji feed) dan
 * menyalakan status **online** driver uji — feed tawaran memang hanya dikirim ke driver yang
 * online, jadi tidak ada cara lain menguji jalur itu.
 */

import { formatRupiah } from '../src/lib/money';
import { CHAT_MESSAGE_MAX_LENGTH, type ChatMessageDTO } from '../src/types/chat';
import type { ChannelEvent } from '../src/types/realtime';

const BASE_URL = process.env.BASE_URL ?? 'http://localhost:8787';
const CUSTOMER_EMAIL = process.env.CUSTOMER_EMAIL ?? 'ayu@example.com';
const OTHER_CUSTOMER_EMAIL = process.env.OTHER_CUSTOMER_EMAIL ?? 'dimas@example.com';
const PASSWORD = process.env.CUSTOMER_PASSWORD ?? 'Connect#2026';
const DRIVER_PHONE = process.env.DRIVER_PHONE ?? '081298765401';
// Penumpang untuk uji feed: harus sedang **tidak** punya order aktif, karena aturan
// "satu order aktif per penumpang" berlaku juga di sini.
const FEED_CUSTOMER_EMAIL = process.env.FEED_CUSTOMER_EMAIL ?? 'nadia@example.com';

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

const STAFF_EMAIL = process.env.STAFF_EMAIL ?? 'ops@connect.id';
const STAFF_PASSWORD = process.env.STAFF_PASSWORD ?? PASSWORD;

/**
 * Login dashboard: endpoint form membalas `303` + `Set-Cookie`. Sesi cookie inilah yang
 * dipakai halaman `/simulasi` untuk meminta tiket kanal (browser tidak memegang bearer token).
 */
async function staffLogin(): Promise<string | null> {
  const response = await fetch(`${BASE_URL}/api/auth/login`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ email: STAFF_EMAIL, password: STAFF_PASSWORD }).toString(),
  });

  const setCookie = response.headers.get('set-cookie');
  if (!setCookie) return null;

  return setCookie.split(';')[0] ?? null;
}

function sessionHeaders(session: string | null): Record<string, string> {
  return session ? { cookie: session } : {};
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

/**
 * Membuka socket, dengan opsi `headers` ala Bun bila diminta.
 *
 * Guard origin hanya bisa diuji dengan header `Origin` — hal yang selalu dikirim browser dan
 * tidak pernah dikirim klien native, sehingga bug "halaman sendiri ditolak 403" tidak
 * terlihat oleh skrip ini sampai opsi ini dipakai. Tipe DOM tidak mengenal argumen kedua
 * berupa objek, jadi cast-nya dikurung di satu tempat ini.
 */
function openSocket(url: string, headers?: Record<string, string>): WebSocket {
  if (!headers) return new WebSocket(url);

  return new WebSocket(url, { headers } as never);
}

/** Klien kanal: mengumpulkan event dan menunggu event tertentu. */
class ChannelClient {
  private readonly events: ChannelEvent[] = [];
  private readonly socket: WebSocket;
  private closed = false;
  private closeCode: number | null = null;

  constructor(url: string, ticket: string | null, headers?: Record<string, string>) {
    const target = new URL(url);
    if (ticket) target.searchParams.set('ticket', ticket);

    this.socket = openSocket(target.toString(), headers);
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

  /** Ringkasan untuk mendiagnosis kegagalan: socket masih hidup? event apa saja yang datang? */
  snapshot(): { closed: boolean; closeCode: number | null; types: string[] } {
    return {
      closed: this.closed,
      closeCode: this.closeCode,
      types: this.events.map((event) => event.type),
    };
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
    const pending = await api<{ data: OrderData[] }>('GET', '/api/v1/orders?limit=10', {
      token: customerToken,
    });
    const candidate = pending.body.data.find(
      (item) => item.status === 'pending' || item.status === 'searching_driver',
    );

    if (!candidate) {
      fail(
        `tidak bisa membuat order (HTTP ${created.status}) dan tidak ada order pending; selesaikan order aktif dulu`,
      );
      process.exit(1);
    }

    orderId = candidate.id;
    pass(`memakai order pending yang ada: ${orderId}`);
  }

  say('2. Tiket kanal & batas akses');
  const ticketForOther = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${orderId}/channel-ticket`,
    {
      token: other.body.data.access_token,
    },
  );
  check(`penumpang lain ditolak (HTTP ${ticketForOther.status})`, ticketForOther.status === 404);

  const ticketForUnassignedDriver = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${orderId}/channel-ticket`,
    { token: driverToken },
  );
  check(
    `driver belum ditugaskan ditolak (HTTP ${ticketForUnassignedDriver.status})`,
    ticketForUnassignedDriver.status === 404,
  );

  const anonymousTicket = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${orderId}/channel-ticket`,
  );
  check(`tanpa token ditolak (HTTP ${anonymousTicket.status})`, anonymousTicket.status === 401);

  const plainGet = await api<{ error: { code: string } }>(
    'GET',
    `/api/v1/orders/${orderId}/channel?ticket=x`,
  );
  check(
    `GET tanpa upgrade → 426 (dapat ${plainGet.status} ${plainGet.body?.error?.code ?? ''})`,
    plainGet.status === 426,
  );

  const ticket = await api<{ data: TicketData }>(
    'POST',
    `/api/v1/orders/${orderId}/channel-ticket`,
    {
      token: customerToken,
    },
  );
  check('tiket kanal diterbitkan untuk penumpang', ticket.status === 200);
  check(
    `URL kanal memakai ws/wss (${ticket.body.data.url})`,
    /^wss?:\/\//.test(ticket.body.data.url),
  );
  check('tiket berumur pendek (60 dtk)', ticket.body.data.expires_in_seconds === 60);

  const channelUrl = ticket.body.data.url;

  const withoutTicket = new ChannelClient(channelUrl, null);
  const closedWithoutTicket = await withoutTicket.waitUntilClosed(8_000);
  check(
    `tanpa tiket tidak terhubung (kode ${closedWithoutTicket})`,
    closedWithoutTicket !== null && closedWithoutTicket !== 1000,
  );
  withoutTicket.close();

  const invalidTicket = new ChannelClient(channelUrl, 'tiket-palsu');
  const closedWithBadTicket = await invalidTicket.waitUntilClosed(8_000);
  check(
    `tiket palsu ditolak (kode ${closedWithBadTicket})`,
    closedWithBadTicket !== null && closedWithBadTicket !== 1000,
  );
  invalidTicket.close();

  // Guard origin: halaman di host worker ini sendiri **wajib** bisa menyambung (dashboard
  // menyimak kanal dari domain yang sama), sedangkan origin asing ditolak. Regresi di sini
  // pernah membuat `/simulasi` mati total di browser (`NS_ERROR_WEBSOCKET_CONNECTION_REFUSED`)
  // padahal permintaan tiketnya `200` — karena itu diperiksa sebagai bagian kontrak.
  const ownOrigin = new URL(channelUrl).origin.replace(/^ws/, 'http');

  const ownOriginClient = new ChannelClient(channelUrl, ticket.body.data.ticket, {
    origin: ownOrigin,
  });
  const ownOriginReady = await ownOriginClient.waitFor((event) => event.type === 'ready', 8_000);
  check(`halaman host sendiri (Origin ${ownOrigin}) boleh menyambung`, ownOriginReady !== null);
  ownOriginClient.close();

  const foreignOriginClient = new ChannelClient(channelUrl, ticket.body.data.ticket, {
    origin: 'https://jahat.example.com',
  });
  const closedWithForeignOrigin = await foreignOriginClient.waitUntilClosed(8_000);
  check(
    `origin asing ditolak (kode ${closedWithForeignOrigin})`,
    closedWithForeignOrigin !== null && closedWithForeignOrigin !== 1000,
  );
  foreignOriginClient.close();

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
  const prematureEvent = await customerChannel.waitFor(
    (event) => event.type === 'driver.location',
    1_500,
  );
  check('tidak ada event lokasi sebelum ACC', prematureEvent === null);

  const pendingBeforeAccept = await api<{ data: { status: string } }>(
    'GET',
    `/api/v1/orders/${orderId}/track`,
    {
      token: customerToken,
    },
  );
  check('track masih `pending` sebelum ACC', pendingBeforeAccept.body.data.status === 'pending');

  say('5. Transisi status terdorong lewat kanal');
  const accept = await api('POST', `/api/v1/orders/${orderId}/accept`, { token: driverToken });
  check('driver menerima order', accept.status === 200);

  const assignedEvent = await customerChannel.waitFor(
    (event) => event.type === 'order.status' && event.status === 'driver_assigned',
    8_000,
  );
  check(
    `penumpang menerima \`order.status: driver_assigned\`${assignedEvent ? '' : ` (diagnosa: ${JSON.stringify(customerChannel.snapshot())})`}`,
    assignedEvent !== null,
  );

  const driverTicket = await api<{ data: TicketData }>(
    'POST',
    `/api/v1/orders/${orderId}/channel-ticket`,
    {
      token: driverToken,
    },
  );
  check('driver yang ditugaskan boleh minta tiket', driverTicket.status === 200);

  const driverChannel = new ChannelClient(
    channelUrl,
    driverTicket.status === 200 ? driverTicket.body.data.ticket : null,
  );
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
    (event) =>
      event.type === 'driver.location' && event.driver_location.lat === onTheWayToPickup.lat,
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
    (event) =>
      event.type === 'driver.location' && event.driver_location.lat === onTheWayToPickup.lat,
    8_000,
  );
  check('penumpang menerima event lokasi yang sama', customerSeesSame !== null);
  check(
    'saat penjemputan leg event adalah `pickup`',
    customerSeesSame?.type === 'driver.location' && customerSeesSame.route?.leg === 'pickup',
  );

  const completedPickup = await api('POST', `/api/v1/orders/${orderId}/pickup-complete`, {
    token: driverToken,
  });
  check('tombol "sudah sampai"', completedPickup.status === 200);

  const tripEvent = await customerChannel.waitFor(
    (event) => event.type === 'order.status' && event.status === 'trip_started',
    8_000,
  );
  check('penumpang menerima `order.status: trip_started`', tripEvent !== null);

  await api('POST', '/api/v1/driver/location', {
    token: driverToken,
    body: {
      lat: PICKUP.lat + (DROP.lat - PICKUP.lat) * 0.5,
      lng: PICKUP.lng + (DROP.lng - PICKUP.lng) * 0.5,
    },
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

  say('6. Staf dashboard menyimak kanal yang sama (tiket lewat sesi cookie)');

  const staffTicketWithoutSession = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/admin/orders/${orderId}/channel-ticket`,
  );
  check('tanpa sesi staf tiket ditolak 401', staffTicketWithoutSession.status === 401);

  const staffSession = await staffLogin();
  check('login staf (sesi cookie)', staffSession !== null);

  const staffTicket = await api<{ data: TicketData }>(
    'POST',
    `/api/v1/admin/orders/${orderId}/channel-ticket`,
    {
      headers: sessionHeaders(staffSession),
    },
  );
  check('staf dengan sesi boleh minta tiket', staffTicket.status === 200);

  const staffChannel = new ChannelClient(
    staffTicket.status === 200 ? staffTicket.body.data.url : `${channelUrl}?unused=1`,
    staffTicket.status === 200 ? staffTicket.body.data.ticket : null,
  );
  const staffReady = await staffChannel.waitFor((event) => event.type === 'ready', 8_000);
  check('kanal staf tersambung', staffReady !== null);
  check(
    'peran kanal staf dikenali server',
    staffReady?.type === 'ready' && staffReady.role === 'staff',
  );

  // Staf harus menerima siaran yang sama dengan penumpang — inilah yang membuat peta
  // di halaman simulasi tidak perlu menebak posisi sendiri.
  await api('POST', '/api/v1/driver/location', {
    token: driverToken,
    body: {
      lat: PICKUP.lat + (DROP.lat - PICKUP.lat) * 0.75,
      lng: PICKUP.lng + (DROP.lng - PICKUP.lng) * 0.75,
    },
  });

  const staffSeesLocation = await staffChannel.waitFor(
    (event) => event.type === 'driver.location' && event.route?.leg === 'trip',
    8_000,
  );
  check('staf menerima `driver.location` pada leg pengantaran', staffSeesLocation !== null);

  say('7. Kanal feed: permintaan masuk (staf) & tawaran order (driver)');

  const staffFeedWithoutSession = await api<{ error: { code: string } }>(
    'POST',
    '/api/v1/admin/simulation/requests/channel-ticket',
  );
  check(
    `tiket feed staf tanpa sesi ditolak (HTTP ${staffFeedWithoutSession.status})`,
    staffFeedWithoutSession.status === 401,
  );

  const staffFeedTicket = await api<{ data: TicketData }>(
    'POST',
    '/api/v1/admin/simulation/requests/channel-ticket',
    { headers: sessionHeaders(staffSession) },
  );
  check('staf dengan sesi boleh minta tiket feed', staffFeedTicket.status === 200);

  const staffFeed = new ChannelClient(
    staffFeedTicket.status === 200 ? staffFeedTicket.body.data.url : `${channelUrl}?unused=1`,
    staffFeedTicket.status === 200 ? staffFeedTicket.body.data.ticket : null,
  );
  const staffFeedReady = await staffFeed.waitFor((event) => event.type === 'ready', 8_000);
  check('kanal feed staf tersambung', staffFeedReady !== null);
  check(
    'feed staf memakai peran `staff`',
    staffFeedReady?.type === 'ready' && staffFeedReady.role === 'staff',
  );

  const driverFeedWithoutToken = await api<{ error: { code: string } }>(
    'POST',
    '/api/v1/driver/orders/channel-ticket',
  );
  check(
    `tiket feed driver tanpa token ditolak (HTTP ${driverFeedWithoutToken.status})`,
    driverFeedWithoutToken.status === 401,
  );

  const driverFeedTicket = await api<{ data: TicketData }>(
    'POST',
    '/api/v1/driver/orders/channel-ticket',
    {
      token: driverToken,
    },
  );
  check('driver boleh minta tiket feed tawaran', driverFeedTicket.status === 200);
  check(
    `URL feed driver benar (${driverFeedTicket.status === 200 ? driverFeedTicket.body.data.url : '-'})`,
    driverFeedTicket.status === 200 &&
      driverFeedTicket.body.data.url.endsWith('/api/v1/driver/orders/channel'),
  );

  const driverFeed = new ChannelClient(
    driverFeedTicket.status === 200 ? driverFeedTicket.body.data.url : `${channelUrl}?unused=1`,
    driverFeedTicket.status === 200 ? driverFeedTicket.body.data.ticket : null,
  );
  const driverFeedReady = await driverFeed.waitFor((event) => event.type === 'ready', 8_000);
  check('kanal feed driver tersambung', driverFeedReady !== null);

  // Driver harus online di dekat titik jemput: feed tawaran hanya menyasar driver yang
  // posisinya diketahui dan statusnya online, seperti order nyata yang ditawarkan.
  const feedPickup = {
    lat: PICKUP.lat + 0.002,
    lng: PICKUP.lng + 0.002,
    address: 'Titik jemput uji feed',
  };
  const feedDrop = { lat: DROP.lat, lng: DROP.lng, address: 'Tujuan uji feed' };

  const availability = await api('POST', '/api/v1/driver/availability', {
    token: driverToken,
    body: { is_online: true, lat: feedPickup.lat, lng: feedPickup.lng },
  });
  check(`driver uji diset online (HTTP ${availability.status})`, availability.status === 200);

  const feedCustomer = await api<{ data: LoginData }>('POST', '/api/v1/auth/login', {
    body: { email: FEED_CUSTOMER_EMAIL, password: PASSWORD },
  });
  check(`login penumpang uji feed (${FEED_CUSTOMER_EMAIL})`, feedCustomer.status === 200);

  const feedOrder = await api<{ data: OrderData }>('POST', '/api/v1/orders', {
    token: feedCustomer.body.data.access_token,
    headers: { 'Idempotency-Key': `feed-check-${Date.now()}-${Math.random()}` },
    body: { service_type: 'motor', payment_method: 'cash', pickup: feedPickup, drop: feedDrop },
  });
  check(`order baru untuk uji feed dibuat (HTTP ${feedOrder.status})`, feedOrder.status === 201);

  const feedOrderId = feedOrder.body.data.id;

  // Percakapan butuh lawan bicara: order yang belum punya driver belum punya ruang chat,
  // jadi ini bukan "belum diimplementasikan" melainkan aturan yang memang dijaga server.
  const chatTanpaDriver = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${feedOrderId}/messages`,
    { token: feedCustomer.body.data.access_token, body: { body: 'Halo, masih ada driver?' } },
  );
  check(
    `chat sebelum ada driver ditolak (HTTP ${chatTanpaDriver.status} ${chatTanpaDriver.body?.error?.code ?? ''})`,
    chatTanpaDriver.status === 409 &&
      chatTanpaDriver.body?.error?.code === 'ORDER_DRIVER_NOT_ASSIGNED',
  );

  const availableEvent = await staffFeed.waitFor(
    (event) => event.type === 'request.available' && event.request.id === feedOrderId,
    10_000,
  );
  check('feed staf menerima `request.available` lengkap dengan kartunya', availableEvent !== null);
  if (availableEvent?.type === 'request.available') {
    pass(
      `kartu: ${availableEvent.request.code} · ${availableEvent.request.customer.name} · ${formatRupiah(
        availableEvent.request.total,
      )}`,
    );
  }

  const offerEvent = await driverFeed.waitFor(
    (event) => event.type === 'order.available' && event.offer.order_id === feedOrderId,
    10_000,
  );
  check('feed driver menerima `order.available`', offerEvent !== null);
  if (offerEvent?.type === 'order.available') {
    const distance = offerEvent.offer.distance_to_pickup_meters;
    check(
      `jarak tawaran masuk radius 5 km (${distance === null ? '-' : `${Math.round(distance)} m`})`,
      distance !== null && distance <= 5_000,
    );
  }

  // Order dibatalkan: kedua feed harus membersihkan kartunya, bukan menunggu klien sadar
  // sendiri bahwa order itu sudah tidak ada.
  const feedCancelled = await api('POST', `/api/v1/orders/${feedOrderId}/cancel`, {
    token: feedCustomer.body.data.access_token,
    headers: { 'Idempotency-Key': `feed-cancel-${Date.now()}-${Math.random()}` },
    body: { reason: 'Uji kanal feed realtime' },
  });
  check(`order uji feed dibatalkan (HTTP ${feedCancelled.status})`, feedCancelled.status === 200);

  const chatSetelahBatal = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${feedOrderId}/messages`,
    { token: feedCustomer.body.data.access_token, body: { body: 'Halo?' } },
  );
  check(
    `chat di order yang dibatalkan ditutup (HTTP ${chatSetelahBatal.status} ${chatSetelahBatal.body?.error?.code ?? ''})`,
    chatSetelahBatal.status === 409 && chatSetelahBatal.body?.error?.code === 'CHAT_CLOSED',
  );

  const removedEvent = await staffFeed.waitFor(
    (event) => event.type === 'request.removed' && event.request_id === feedOrderId,
    10_000,
  );
  check('feed staf menerima `request.removed`', removedEvent !== null);
  check(
    `alasan penghapusan = cancelled (${removedEvent?.type === 'request.removed' ? removedEvent.reason : '-'})`,
    removedEvent?.type === 'request.removed' && removedEvent.reason === 'cancelled',
  );

  const offerRemoved = await driverFeed.waitFor(
    (event) => event.type === 'order.removed' && event.order_id === feedOrderId,
    10_000,
  );
  check('feed driver menerima `order.removed`', offerRemoved !== null);

  staffFeed.close();
  driverFeed.close();

  say('8. Chat penumpang ↔ driver (kanal order yang sama)');

  const customerMessage = await api<{ data: ChatMessageDTO }>(
    'POST',
    `/api/v1/orders/${orderId}/messages`,
    {
      token: customerToken,
      body: { body: 'Saya tunggu di depan halte, pakai jaket biru' },
    },
  );
  check(
    `penumpang mengirim pesan (HTTP ${customerMessage.status})`,
    customerMessage.status === 201,
  );
  check(
    'pesan tercatat atas nama penumpang',
    customerMessage.body.data?.sender_role === 'customer',
  );
  check(
    `nama pengirim ikut dikirim (${customerMessage.body.data?.sender_name || '-'})`,
    (customerMessage.body.data?.sender_name ?? '').length > 0,
  );
  check('pesan baru belum bertanda dibaca', customerMessage.body.data?.read_at === null);

  const driverSeesChat = await driverChannel.waitFor(
    (event) => event.type === 'chat.message' && event.message.id === customerMessage.body.data.id,
    8_000,
  );
  check(
    `driver menerima \`chat.message\` seketika${driverSeesChat ? '' : ` (diagnosa: ${JSON.stringify(driverChannel.snapshot())})`}`,
    driverSeesChat !== null,
  );
  if (driverSeesChat?.type === 'chat.message') {
    pass(`isi: "${driverSeesChat.message.body}" dari ${driverSeesChat.message.sender_name}`);
  }

  const emptyMessage = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${orderId}/messages`,
    {
      token: customerToken,
      body: { body: '   ' },
    },
  );
  check(`pesan kosong ditolak 400 (dapat ${emptyMessage.status})`, emptyMessage.status === 400);

  const tooLongMessage = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${orderId}/messages`,
    { token: customerToken, body: { body: 'a'.repeat(CHAT_MESSAGE_MAX_LENGTH + 1) } },
  );
  check(
    `pesan lebih dari ${CHAT_MESSAGE_MAX_LENGTH} karakter ditolak 400 (dapat ${tooLongMessage.status})`,
    tooLongMessage.status === 400,
  );

  const otherChat = await api<{ error: { code: string } }>(
    'GET',
    `/api/v1/orders/${orderId}/messages`,
    {
      token: other.body.data.access_token,
    },
  );
  check(
    `penumpang lain tidak bisa membaca percakapan (HTTP ${otherChat.status})`,
    otherChat.status === 404,
  );

  const anonymousChat = await api<{ error: { code: string } }>(
    'GET',
    `/api/v1/orders/${orderId}/messages`,
  );
  check(`tanpa token ditolak (HTTP ${anonymousChat.status})`, anonymousChat.status === 401);

  const driverMessage = await api<{ data: ChatMessageDTO }>(
    'POST',
    `/api/v1/orders/${orderId}/messages`,
    {
      token: driverToken,
      body: { body: 'Siap, saya berhenti di depan halte' },
    },
  );
  check(`driver membalas (HTTP ${driverMessage.status})`, driverMessage.status === 201);
  check('balasan tercatat atas nama driver', driverMessage.body.data?.sender_role === 'driver');

  const customerSeesReply = await customerChannel.waitFor(
    (event) => event.type === 'chat.message' && event.message.id === driverMessage.body.data.id,
    8_000,
  );
  check('penumpang menerima balasan lewat kanal', customerSeesReply !== null);

  // Layar chat driver dibuka: riwayat turun sebagai snapshot dan sekaligus menandai pesan
  // penumpang sebagai dibaca. Tidak ada aksi "tandai dibaca" terpisah yang bisa terlupa.
  const driverThread = await api<{ data: ChatMessageDTO[] }>(
    'GET',
    `/api/v1/orders/${orderId}/messages`,
    {
      token: driverToken,
    },
  );
  check(
    `driver membaca riwayat (${driverThread.body.data?.length ?? 0} pesan)`,
    driverThread.status === 200 && (driverThread.body.data?.length ?? 0) >= 2,
  );
  check(
    'riwayat terurut lama → baru',
    (driverThread.body.data ?? []).every(
      (message, index, all) => index === 0 || all[index - 1]!.created_at <= message.created_at,
    ),
  );
  check(
    'pesan penumpang langsung bertanda dibaca di respons yang sama',
    driverThread.body.data?.some(
      (message) => message.sender_role === 'customer' && message.read_at !== null,
    ) ?? false,
  );

  const readEvent = await customerChannel.waitFor(
    (event) =>
      event.type === 'chat.read' && event.last_read_message_id === customerMessage.body.data.id,
    8_000,
  );
  check(
    `penumpang menerima tanda dibaca \`chat.read\`${readEvent ? '' : ` (diagnosa: ${JSON.stringify(customerChannel.snapshot())})`}`,
    readEvent !== null,
  );

  // Penambal celah setelah kanal tersambung ulang: klien mengirim id pesan terakhir yang
  // dipegangnya dan hanya menerima sisanya — bukan seluruh riwayat lagi.
  const newer = await api<{ data: ChatMessageDTO[] }>(
    'GET',
    `/api/v1/orders/${orderId}/messages?after=${customerMessage.body.data.id}`,
    { token: customerToken },
  );
  check(`mode \`after\` menjawab 200 (${newer.status})`, newer.status === 200);
  check(
    'mode `after` hanya memuat pesan yang lebih baru',
    (newer.body.data ?? []).every((message) => message.id !== customerMessage.body.data.id) &&
      (newer.body.data ?? []).some((message) => message.id === driverMessage.body.data.id),
  );
  check(
    'pesan driver bertanda dibaca setelah penumpang membuka layarnya',
    newer.body.data?.some(
      (message) => message.id === driverMessage.body.data.id && message.read_at !== null,
    ) ?? false,
  );

  say('9. Beres-beres');
  const completed = await api('POST', `/api/v1/orders/${orderId}/complete`, { token: driverToken });
  check('order ditutup', completed.status === 200);

  const completedEvent = await customerChannel.waitFor(
    (event) => event.type === 'order.status' && event.status === 'completed',
    8_000,
  );
  check('penumpang menerima `order.status: completed`', completedEvent !== null);

  const staffSeesCompletion = await staffChannel.waitFor(
    (event) => event.type === 'order.status' && event.status === 'completed',
    8_000,
  );
  check('staf menerima `order.status: completed`', staffSeesCompletion !== null);

  // Setelah perjalanan selesai percakapan menjadi **baca saja**: riwayatnya tetap terbuka
  // (kasus barang tertinggal), tapi klien tidak bisa lagi memulai percakapan baru.
  const readAfterCompletion = await api<{ data: ChatMessageDTO[] }>(
    'GET',
    `/api/v1/orders/${orderId}/messages`,
    {
      token: customerToken,
    },
  );
  check(
    `riwayat tetap bisa dibaca setelah selesai (HTTP ${readAfterCompletion.status}, ${readAfterCompletion.body.data?.length ?? 0} pesan)`,
    readAfterCompletion.status === 200 && (readAfterCompletion.body.data?.length ?? 0) >= 2,
  );

  const sendAfterCompletion = await api<{ error: { code: string } }>(
    'POST',
    `/api/v1/orders/${orderId}/messages`,
    {
      token: customerToken,
      body: { body: 'Barang saya tertinggal' },
    },
  );
  check(
    `mengirim setelah selesai ditutup (HTTP ${sendAfterCompletion.status} ${sendAfterCompletion.body?.error?.code ?? ''})`,
    sendAfterCompletion.status === 409 && sendAfterCompletion.body?.error?.code === 'CHAT_CLOSED',
  );

  customerChannel.close();
  driverChannel.close();
  staffChannel.close();

  const afterClose = await driverChannel.waitUntilClosed(8_000);
  check(`socket ditutup bersih (kode ${afterClose})`, afterClose !== null);

  if (failures > 0) {
    console.error(`\n\u001b[31m${failures} pemeriksaan gagal.\u001b[0m`);
    process.exit(1);
  }

  console.log('\n\u001b[32mSemua pemeriksaan kanal realtime lolos.\u001b[0m');
}

await main();
