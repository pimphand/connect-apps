import { DurableObject } from 'cloudflare:workers';

import {
  CHANNEL_HEARTBEAT_SECONDS,
  CHANNEL_PROTOCOL_VERSION,
  isChannelClientMessage,
  type ChannelEvent,
} from '@/types/realtime';

import { CHANNEL_TICKET_HEADER, verifyChannelTicket } from './channel-ticket';

/** Pola path kanal; DO mengambil id order langsung dari URL request. */
const CHANNEL_PATH = /^\/api\/v1\/orders\/([^/]+)\/channel$/;

interface SocketAttachment {
  role: 'customer' | 'driver';
  orderId: string;
  connectedAt: string;
}

/**
 * Satu Durable Object per order (`idFromName(orderId)`) yang memegang koneksi
 * WebSocket penumpang & driver order itu, lalu menyiarkan event realtime.
 *
 * Alasan memakai Durable Object: Worker biasa stateless — request `POST
 * /driver/location` tidak bisa "mendorong" apa pun ke koneksi yang dipegang
 * isolate lain. DO menjadi titik pertemuan untuk order tersebut.
 *
 * WebSocket Hibernation (`acceptWebSocket` + `getWebSockets`) dipakai agar DO
 * boleh dibuang dari memori saat tidak ada aktivitas tanpa memutus socket — jadi
 * koneksi idle tidak membebani CPU. Karena itu identitas socket disimpan sebagai
 * attachment, bukan sebagai field kelas (field akan hilang saat hibernasi).
 */
export class OrderChannel extends DurableObject<Env> {
  /** Diterima dari worker entry (src/worker.ts) setelah tiket & kepemilikan order diverifikasi. */
  override async fetch(request: Request): Promise<Response> {
    if (request.headers.get('upgrade')?.toLowerCase() !== 'websocket') {
      return json({ code: 'UPGRADE_REQUIRED', message: 'Kanal ini hanya melayani WebSocket.' }, 426);
    }

    // Pertahanan berlapis: worker entry sudah memvalidasi, DO memvalidasi lagi
    // supaya stub yang dipanggil dari jalur lain tidak menjadi celah.
    const url = new URL(request.url);
    const orderId = CHANNEL_PATH.exec(url.pathname)?.[1] ?? '';
    const ticket = url.searchParams.get('ticket') ?? request.headers.get(CHANNEL_TICKET_HEADER) ?? '';
    const claims = await verifyChannelTicket(ticket, orderId);

    if (!claims) {
      return json(
        { code: 'CHANNEL_TICKET_INVALID', message: 'Tiket kanal tidak valid atau kedaluwarsa.' },
        401,
      );
    }

    const pair = new WebSocketPair();

    this.ctx.acceptWebSocket(pair[1]);
    pair[1].serializeAttachment({
      role: claims.role,
      orderId: claims.orderId,
      connectedAt: new Date().toISOString(),
    } satisfies SocketAttachment);

    send(pair[1], {
      type: 'ready',
      protocol_version: CHANNEL_PROTOCOL_VERSION,
      order_id: claims.orderId,
      role: claims.role,
      heartbeat_seconds: CHANNEL_HEARTBEAT_SECONDS,
      at: new Date().toISOString(),
    });

    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  /** Dipanggil worker lain lewat RPC. Mengembalikan jumlah socket yang menerima event. */
  async broadcast(event: ChannelEvent): Promise<number> {
    const payload = JSON.stringify(event);
    let delivered = 0;

    for (const socket of this.ctx.getWebSockets()) {
      try {
        socket.send(payload);
        delivered += 1;
      } catch {
        // Socket sudah tertutup; close/error handler runtime akan membersihkannya.
      }
    }

    return delivered;
  }

  /** Pemantauan ringan (dipakai skrip pengecekan/ops). */
  async stats(): Promise<{ sockets: number; roles: string[] }> {
    const roles = new Set<string>();

    for (const socket of this.ctx.getWebSockets()) {
      const attachment = socket.deserializeAttachment() as SocketAttachment | null;
      if (attachment?.role) roles.add(attachment.role);
    }

    return { sockets: this.ctx.getWebSockets().length, roles: [...roles] };
  }

  override async webSocketMessage(socket: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== 'string') return;

    let parsed: unknown;
    try {
      parsed = JSON.parse(message);
    } catch {
      return;
    }

    // Protokol v1 satu arah: klien hanya boleh mengirim ping. Perintah tulis
    // (lokasi, perubahan status) tetap lewat endpoint HTTP yang punya guard.
    if (!isChannelClientMessage(parsed)) {
      send(socket, { type: 'error', code: 'CHANNEL_UNKNOWN_MESSAGE', at: new Date().toISOString() });
      return;
    }

    send(socket, { type: 'pong', at: new Date().toISOString() });
  }

  override async webSocketClose(socket: WebSocket, code: number, reason: string): Promise<void> {
    try {
      socket.close(code === 1000 ? 1000 : 1001, reason);
    } catch {
      // Sudah tertutup di sisi lain — tidak ada yang perlu dikerjakan.
    }
  }

  override async webSocketError(): Promise<void> {
    // Runtime menutup socket yang error; tidak ada state yang perlu dibersihkan
    // karena daftar socket hidup ada di ctx (hibernation).
  }
}

function send(socket: WebSocket, event: ChannelEvent): void {
  try {
    socket.send(JSON.stringify(event));
  } catch {
    // Klien sudah pergi sebelum pesan terkirim.
  }
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}
