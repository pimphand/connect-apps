import { env } from '@/env';
import {
  CHANNEL_HEARTBEAT_SECONDS,
  CHANNEL_PROTOCOL_VERSION,
  STAFF_REQUESTS_CHANNEL_KEY,
  driverOffersChannelKey,
  type ChannelRole,
} from '@/types/realtime';

import {
  CHANNEL_TICKET_HEADER,
  decodeChannelTicket,
  issueChannelTicket,
  type ChannelTicketClaims,
} from './channel-ticket';

/**
 * Satu tempat yang tahu bentuk semua jalur kanal realtime, kunci kanalnya, dan siapa yang
 * boleh menyimaknya.
 *
 * Pengetahuan ini sengaja tidak dipecah: server HTTP memakai `authorizeChannel` (yang
 * memanggil `resolveChannelRequest` di sini), sedangkan penerbitan tiket memakai
 * `mintChannelTicket`. Kalau aturan path/key ditulis dua kali, kanal feed (permintaan staf
 * dan tawaran driver) mudah berbeda pendapat antara penerbit tiket dan penerima socket.
 */

export type ChannelKind = 'order' | 'staff-requests' | 'driver-offers';

const ORDER_PATH = /^\/api\/v1\/orders\/([^/]+)\/channel$/;
const STAFF_REQUESTS_PATH = '/api/v1/admin/simulation/requests/channel';
const DRIVER_OFFERS_PATH = '/api/v1/driver/orders/channel';

export interface ChannelMatch {
  kind: ChannelKind;
  /** Kanal order: id order dari URL. Kanal feed: null — kuncinya diturunkan dari tiket. */
  orderId: string | null;
}

/** Mengenali jalur kanal. `null` = bukan jalur kanal (request diteruskan ke Astro). */
export function matchChannelPath(pathname: string): ChannelMatch | null {
  if (pathname === STAFF_REQUESTS_PATH) return { kind: 'staff-requests', orderId: null };
  if (pathname === DRIVER_OFFERS_PATH) return { kind: 'driver-offers', orderId: null };

  const order = ORDER_PATH.exec(pathname);
  if (order?.[1]) return { kind: 'order', orderId: order[1] };

  return null;
}

/** Peran yang boleh menyimak tiap jenis kanal. */
export function channelAllowsRole(kind: ChannelKind, role: ChannelRole): boolean {
  if (kind === 'staff-requests') return role === 'staff';
  if (kind === 'driver-offers') return role === 'driver';

  // Kanal order melayani penumpang, driver, maupun staf; kepemilikannya diperiksa ke
  // database (`orderChannelAccess`), bukan dari peran saja.
  return true;
}

/**
 * Kunci kanal yang pantas untuk tiket ini.
 *
 * Kuncinya **selalu** berasal dari URL (kanal order) atau dari identitas di dalam tiket
 * (feed) — tidak pernah dari apa yang dikirim klien. Feed tawaran memakai kunci per driver
 * justru supaya satu driver tidak bisa menyimak tawaran driver lain hanya dengan menebak
 * URL.
 */
export function expectedChannelKey(
  match: ChannelMatch,
  claims: ChannelTicketClaims,
): string | null {
  switch (match.kind) {
    case 'order':
      return match.orderId;
    case 'staff-requests':
      return STAFF_REQUESTS_CHANNEL_KEY;
    case 'driver-offers':
      return driverOffersChannelKey(claims.subjectId);
  }
}

export interface ResolvedChannel {
  kind: ChannelKind;
  /** Kunci kanal di registry realtime (`realtime/hub.ts`). */
  key: string;
  claims: ChannelTicketClaims;
}

export type ChannelResolution =
  ({ ok: true } & ResolvedChannel) | { ok: false; status: number; code: string; message: string };

function reject(status: number, code: string, message: string): ChannelResolution {
  return { ok: false, status, code, message };
}

/**
 * Memutuskan apakah permintaan upgrade ini boleh masuk kanal, dan kanal mana yang dimaksud.
 *
 * Dipakai server HTTP (`authorizeChannel`) yang juga memeriksa kepemilikan order ke
 * database, sehingga tiket saja tidak cukup untuk menyimak order milik orang lain.
 */
export async function resolveChannelRequest(request: Request): Promise<ChannelResolution> {
  const url = new URL(request.url);
  const match = matchChannelPath(url.pathname);
  if (!match) {
    return reject(404, 'CHANNEL_NOT_FOUND', 'Kanal realtime ini tidak dikenal.');
  }

  const ticket = url.searchParams.get('ticket') ?? request.headers.get(CHANNEL_TICKET_HEADER) ?? '';
  const claims = await decodeChannelTicket(ticket);
  if (!claims) {
    return reject(401, 'CHANNEL_TICKET_INVALID', 'Tiket kanal tidak valid atau kedaluwarsa.');
  }

  if (!channelAllowsRole(match.kind, claims.role)) {
    return reject(
      403,
      'CHANNEL_ROLE_NOT_ALLOWED',
      'Peran ini tidak boleh menyimak kanal tersebut.',
    );
  }

  const key = expectedChannelKey(match, claims);
  // Tiket yang diterbitkan untuk kanal lain tidak boleh dipakai di sini.
  if (!key || key !== claims.channelKey) {
    return reject(401, 'CHANNEL_TICKET_INVALID', 'Tiket kanal tidak valid atau kedaluwarsa.');
  }

  return { ok: true, kind: match.kind, key, claims };
}

/** Jalur socket untuk sebuah kanal — dipakai saat menerbitkan tiket. */
export function channelPathFor(kind: ChannelKind, key: string): string {
  switch (kind) {
    case 'order':
      return `/api/v1/orders/${key}/channel`;
    case 'staff-requests':
      return STAFF_REQUESTS_PATH;
    case 'driver-offers':
      return DRIVER_OFFERS_PATH;
  }
}

/** Bentuk jawaban semua endpoint `…/channel-ticket`. */
export interface ChannelTicketDTO {
  url: string;
  ticket: string;
  ticket_header: string;
  ticket_query_param: string;
  expires_in_seconds: number;
  heartbeat_seconds: number;
  protocol_version: number;
}

/** Basis URL publik gateway realtime (`WS_PUBLIC_BASE_URL`), tanpa garis miring akhir. */
export function wsPublicBaseUrl(): string | null {
  const base = env.WS_PUBLIC_BASE_URL?.trim();
  return base ? base.replace(/\/+$/, '') : null;
}

/**
 * URL socket untuk sebuah kanal.
 *
 * `baseUrl` boleh ditulis dengan skema http(s) maupun ws(s) — skemanya dinormalkan ke
 * ws/wss. Tanpa `baseUrl`, host request dipakai (perilaku lama: hanya benar kalau gateway
 * berbagi host dengan aplikasi). Gateway kini berdiri sendiri di port/subdomain terpisah,
 * jadi `WS_PUBLIC_BASE_URL` yang menentukan alamatnya.
 */
export function channelSocketUrl(input: {
  baseUrl: string | null;
  requestUrl: URL;
  kind: ChannelKind;
  key: string;
}): string {
  const path = channelPathFor(input.kind, input.key);
  const base = input.baseUrl?.replace(/\/+$/, '') ?? null;

  if (base) {
    const socketBase = base.replace(/^https:\/\//i, 'wss://').replace(/^http:\/\//i, 'ws://');
    return `${socketBase}${path}`;
  }

  const protocol = input.requestUrl.protocol === 'https:' ? 'wss:' : 'ws:';
  return `${protocol}//${input.requestUrl.host}${path}`;
}

/**
 * Menerbitkan tiket sekaligus URL socket-nya. Endpoint penumpang, driver, staf, dan feed
 * memakai fungsi ini supaya bentuk jawabannya tidak pernah berbeda antar jalur.
 */
export async function mintChannelTicket(input: {
  kind: ChannelKind;
  key: string;
  role: ChannelRole;
  subjectId: string;
  requestUrl: URL;
}): Promise<ChannelTicketDTO> {
  const { ticket, expiresInSeconds } = await issueChannelTicket({
    channelKey: input.key,
    role: input.role,
    subjectId: input.subjectId,
  });

  return {
    url: channelSocketUrl({
      baseUrl: wsPublicBaseUrl(),
      requestUrl: input.requestUrl,
      kind: input.kind,
      key: input.key,
    }),
    ticket,
    ticket_header: CHANNEL_TICKET_HEADER,
    ticket_query_param: 'ticket',
    expires_in_seconds: expiresInSeconds,
    heartbeat_seconds: CHANNEL_HEARTBEAT_SECONDS,
    protocol_version: CHANNEL_PROTOCOL_VERSION,
  };
}
