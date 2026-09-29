import { env } from '@/env';
import { isChannelRole, type ChannelRole } from '@/types/realtime';

/**
 * Tiket kanal realtime: kredensial berumur pendek (60 detik) yang hanya berlaku
 * untuk satu kanal dan satu peran. WebSocket tidak bisa membawa header
 * `Authorization` di semua klien, jadi token akses utama **tidak pernah** masuk
 * URL/log — klien menukarnya dulu lewat endpoint `…/channel-ticket`.
 *
 * Kanal tidak selalu berarti satu order: kanal **feed** (daftar permintaan staf, tawaran
 * order untuk seorang driver) memakai mekanisme yang sama dengan kunci kanal, bukan id
 * order. Karena itu medan payload bernama `channelKey`, meski pada wire tetap `o`.
 *
 * Format: `<base64url(payload)>.<base64url(HMAC-SHA256(payload))>`.
 */
export const CHANNEL_TICKET_TTL_SECONDS = 60;

/** Klien yang tidak bisa menaruh tiket di query string boleh mengirim header ini. */
export const CHANNEL_TICKET_HEADER = 'x-channel-ticket';

export interface ChannelTicketClaims {
  /** Kunci kanal: id order untuk kanal order, atau kunci feed (mis. `staff:requests`). */
  channelKey: string;
  role: ChannelRole;
  /** id penumpang, id driver, atau id staf pemilik tiket. */
  subjectId: string;
  /** epoch detik. */
  expiresAt: number;
}

interface TicketPayload {
  o: string;
  r: ChannelRole;
  s: string;
  e: number;
}

function secret(): string {
  // WS_TOKEN_SECRET disediakan untuk rotasi tiket tanpa mematikan sesi JWT;
  // kalau belum diisi, JWT_SECRET dipakai (TTL tiket hanya 60 detik).
  return env.WS_TOKEN_SECRET ?? env.JWT_SECRET;
}

let cachedKey: { secret: string; key: Promise<CryptoKey> } | null = null;

function hmacKey(): Promise<CryptoKey> {
  const value = secret();
  if (cachedKey?.secret === value) return cachedKey.key;

  const key = crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(value),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign', 'verify'],
  );

  cachedKey = { secret: value, key };
  return key;
}

function toBase64Url(bytes: Uint8Array): string {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);

  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function fromBase64Url(value: string): Uint8Array<ArrayBuffer> {
  const padded = value.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(value.length / 4) * 4, '=');
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);

  for (let index = 0; index < binary.length; index += 1) bytes[index] = binary.charCodeAt(index);

  return bytes;
}

export async function issueChannelTicket(
  input: { channelKey: string; role: ChannelRole; subjectId: string },
  now: number = Date.now(),
): Promise<{ ticket: string; expiresInSeconds: number }> {
  const payload: TicketPayload = {
    o: input.channelKey,
    r: input.role,
    s: input.subjectId,
    e: Math.floor(now / 1000) + CHANNEL_TICKET_TTL_SECONDS,
  };

  const encoded = new TextEncoder().encode(JSON.stringify(payload));
  const signature = await crypto.subtle.sign('HMAC', await hmacKey(), encoded);

  return {
    ticket: `${toBase64Url(encoded)}.${toBase64Url(new Uint8Array(signature))}`,
    expiresInSeconds: CHANNEL_TICKET_TTL_SECONDS,
  };
}

/**
 * Membaca isi tiket setelah tanda tangan + masa berlakunya diverifikasi.
 *
 * **Tidak** memeriksa kanal tujuannya: pemanggil yang memutuskan kunci mana yang pantas
 * untuk tiket ini (lihat `resolveChannelRequest` di `./channels`). Dipisah begini karena
 * kanal feed diturunkan dari identitas di dalam tiket (mis. `driver:{subjek}:offers`),
 * jadi kuncinya belum bisa dibandingkan sebelum isinya dibaca.
 */
export async function decodeChannelTicket(
  ticket: string,
  now: number = Date.now(),
): Promise<ChannelTicketClaims | null> {
  const [payloadPart, signaturePart] = ticket.split('.');
  if (!payloadPart || !signaturePart) return null;

  let encoded: Uint8Array<ArrayBuffer>;
  let signature: Uint8Array<ArrayBuffer>;
  let payload: TicketPayload;

  try {
    encoded = fromBase64Url(payloadPart);
    signature = fromBase64Url(signaturePart);
  } catch {
    return null;
  }

  try {
    if (!(await crypto.subtle.verify('HMAC', await hmacKey(), signature, encoded))) return null;
    payload = JSON.parse(new TextDecoder().decode(encoded)) as TicketPayload;
  } catch {
    return null;
  }

  if (typeof payload?.o !== 'string' || payload.o.length === 0) return null;
  if (!isChannelRole(payload.r)) return null;
  if (typeof payload.s !== 'string' || payload.s.length === 0) return null;
  if (typeof payload.e !== 'number' || payload.e * 1000 <= now) return null;

  return {
    channelKey: payload.o,
    role: payload.r,
    subjectId: payload.s,
    expiresAt: payload.e,
  };
}

/**
 * Memverifikasi tiket **dan** memastikan tiket itu memang diterbitkan untuk kanal ini.
 * Perbandingan `channelKey` penting: tanpa itu, tiket order A bisa dipakai menyadap kanal
 * order B. Tanda tangan diverifikasi lewat `crypto.subtle.verify` (constant-time bawaan
 * runtime).
 */
export async function verifyChannelTicket(
  ticket: string,
  expectedChannelKey: string,
  now: number = Date.now(),
): Promise<ChannelTicketClaims | null> {
  const claims = await decodeChannelTicket(ticket, now);
  if (!claims) return null;

  return claims.channelKey === expectedChannelKey ? claims : null;
}
