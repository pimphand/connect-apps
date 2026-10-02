import { DurableObject } from 'cloudflare:workers';

import { runWithDatabase } from '@/db/client';
import { advanceOrderOfferFromAlarm } from '@/server/offer-scheduler.service';
import {
  CHANNEL_HEARTBEAT_SECONDS,
  CHANNEL_PROTOCOL_VERSION,
  isChannelClientMessage,
  type ChannelEvent,
  type ChannelRole,
} from '@/types/realtime';

import { resolveChannelRequest, type ChannelKind } from './channels';

interface SocketAttachment {
  role: ChannelRole;
  kind: ChannelKind;
  /** Kunci kanal: id order, `staff:requests`, atau `driver:{id}:offers`. */
  channelKey: string;
  connectedAt: string;
}

/**
 * Satu Durable Object per kanal, yang memegang koneksi WebSocket penyimaknya lalu
 * menyiarkan event realtime. Tiga jenis kanal memakai kelas yang sama:
 *
 * - **order** — kunci = id order (`/api/v1/orders/{id}/channel`); penyimaknya penumpang,
 *   driver, dan staf.
 * - **staff-requests** — kunci = `staff:requests`; daftar permintaan penumpang tanpa
 *   driver untuk halaman `/simulasi`.
 * - **driver-offers** — kunci = `driver:{id}:offers`; tawaran order di sekitar satu driver.
 *
 * Kelasnya tidak peduli apa arti kunci itu: ia hanya menerima koneksi yang tiketnya sah
 * untuk kunci tersebut, lalu menyiarkan apa yang dikirim pemanggil. Semua keputusan tentang
 * jalur, kunci, dan peran ada di `./channels` supaya worker entry dan DO tidak bisa berbeda
 * pendapat.
 *
 * Alasan memakai Durable Object: Worker biasa stateless — request `POST
 * /driver/location` tidak bisa "mendorong" apa pun ke koneksi yang dipegang
 * isolate lain. DO menjadi titik pertemuan untuk kanal tersebut.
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
    const resolved = await resolveChannelRequest(request);
    if (!resolved.ok) {
      return json({ code: resolved.code, message: resolved.message }, resolved.status);
    }

    const { kind, key, claims } = resolved;
    const pair = new WebSocketPair();

    this.ctx.acceptWebSocket(pair[1]);
    pair[1].serializeAttachment({
      role: claims.role,
      kind,
      channelKey: key,
      connectedAt: new Date().toISOString(),
    } satisfies SocketAttachment);

    send(pair[1], {
      type: 'ready',
      protocol_version: CHANNEL_PROTOCOL_VERSION,
      // Medan ini bernama `order_id` demi kompatibilitas klien mobile; pada kanal feed
      // isinya kunci kanal (mis. `staff:requests`), bukan id order.
      order_id: key,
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

  /**
   * Menyetel alarm tawaran order ini pada `atMs` (epoch milidetik).
   *
   * Alarm inilah yang membuat jendela 15 detik benar-benar 15 detik: Cron Trigger Cloudflare
   * minimumnya satu menit, jadi tanpa alarm, gelombang berikutnya baru ditawarkan hingga satu
   * menit setelah tawaran sebelumnya habis. DO order sudah ada satu per order, jadi tidak ada
   * instance baru yang perlu dibuat.
   */
  async scheduleOfferDeadline(atMs: number): Promise<void> {
    await this.ctx.storage.setAlarm(atMs);
  }

  /** Membatalkan alarm tawaran; dipanggil begitu order punya driver atau dibatalkan. */
  async clearOfferDeadline(): Promise<void> {
    await this.ctx.storage.deleteAlarm();
  }

  /**
   * Alarm: saatnya mengevaluasi gelombang tawaran order ini — tandai tawaran yang lewat
   * jendela, beri tahu driver yang tidak merespons, lalu tawarkan gelombang berikutnya.
   *
   * Handler menyetel ulang alarm untuk gelombang baru; pada order yang sudah tidak layak
   * (sudah punya driver / dibatalkan) ia berhenti tanpa alarm. Nama DO adalah id order —
   * itulah yang menghubungkan alarm dengan order yang dimaksud.
   */
  override async alarm(): Promise<void> {
    const orderId = this.ctx.id.name;
    if (!orderId) return;

    const nextAlarmAt = await runWithDatabase(this.env, () =>
      advanceOrderOfferFromAlarm(orderId),
    );
    if (nextAlarmAt !== null) await this.ctx.storage.setAlarm(nextAlarmAt);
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
