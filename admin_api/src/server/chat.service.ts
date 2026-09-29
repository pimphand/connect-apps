import { and, asc, desc, eq, gt, inArray, isNull, or } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, orderMessages, orders, users } from '@/db/schema';
import { AppError, conflict, notFound } from '@/lib/http/errors';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';
import { publishOrderEvent } from '@/realtime/publish';
import { chatIsWritable, type ChatMessageDTO, type ChatSenderRole } from '@/types/chat';
import type { OrderStatus } from '@/types/orders';

import { toChatMessageDTO, type OrderMessageRow } from './dto';
import { orderAllowsChannelViewer } from './order.service';
import { cursorCondition } from './paging';

/**
 * Chat penumpang ↔ driver per order (lihat docs/chat_api.md).
 *
 * Kenapa bukan sekadar endpoint tulis-baca: percakapan ini hidup di kanal realtime yang
 * sudah ada (kanal order). Fungsi di file ini hanya bertanggung jawab menyimpan pesan dan
 * menyiarkannya; **tidak ada** polling di sisi klien — snapshot saat tersambung, lalu
 * `chat.message` yang menjaga layar tetap segar.
 */

/** Peran pemilik percakapan. Staf tidak punya kotak masuk chat (lihat docs/chat_api.md). */
export interface ChatViewer {
  role: ChatSenderRole;
  /** id baris `users` untuk penumpang, id baris `drivers` untuk driver. */
  id: string;
}

/**
 * Jendela pesan bawaan saat klien membuka layar chat.
 *
 * Dipilih 50 (bukan 20 seperti daftar lain) karena ini bukan daftar yang ditelusuri
 * halaman demi halaman: satu layar chat dibuka dan langsung perlu konteks percakapan.
 */
const CHAT_WINDOW_LIMIT = 50;

/** Batas kirim: 30 pesan per menit per pihak per order. */
const CHAT_SEND_LIMIT = 30;
const CHAT_SEND_WINDOW_SECONDS = 60;

interface ChatOrder {
  id: string;
  status: OrderStatus;
  customerId: string;
  customerName: string;
  driverId: string | null;
  driverName: string | null;
}

function chatOrderQuery() {
  return db
    .select({
      id: orders.id,
      status: orders.status,
      customerId: orders.customerId,
      customerName: users.name,
      driverId: orders.driverId,
      driverName: drivers.name,
    })
    .from(orders)
    .innerJoin(users, eq(users.id, orders.customerId))
    .leftJoin(drivers, eq(drivers.id, orders.driverId));
}

/**
 * Order + nama kedua pemilik percakapan dalam satu query.
 *
 * Query ini sekaligus menjawab tiga kebutuhan: aturan kapan boleh menulis (`status`,
 * `driverId`), nama pengirim untuk DTO, dan hak akses pemanggil — lewat
 * `orderAllowsChannelViewer` yang juga dipakai endpoint tiket kanal, jadi aturan
 * kepemilikannya tidak pernah punya dua versi. Order milik orang lain dibalas 404,
 * bukan 403, supaya keberadaannya tidak bocor.
 */
async function loadChatOrder(orderId: string, viewer: ChatViewer): Promise<ChatOrder> {
  const [row] = await chatOrderQuery().where(eq(orders.id, orderId)).limit(1);

  if (!row || !orderAllowsChannelViewer(row, { role: viewer.role, subjectId: viewer.id })) {
    throw notFound('Order tidak ditemukan.');
  }

  return row;
}

function senderNameIn(order: ChatOrder, role: ChatSenderRole): string {
  if (role === 'customer') return order.customerName;

  // Driver bisa dihapus (`orders.driver_id` jadi null) sementara pesan lamanya tetap ada.
  return order.driverName ?? 'Driver';
}

interface MessageWindow {
  items: OrderMessageRow[];
  hasMore: boolean;
  nextCursor: string | null;
}

/**
 * Halaman **terbaru**: pesan terakhir `limit` buah, diurutkan lama → baru untuk klien.
 * Cursor (kalau ada) berarti \"lebih lama dari ini\" sehingga klien bisa menggulir ke atas.
 */
async function latestMessages(input: {
  orderId: string;
  cursor: string | undefined;
  limit: number;
}): Promise<MessageWindow> {
  const cursor = input.cursor ? decodeCursor(input.cursor) : null;

  const rows = await db
    .select()
    .from(orderMessages)
    .where(
      and(
        eq(orderMessages.orderId, input.orderId),
        cursorCondition(orderMessages.createdAt, orderMessages.id, cursor),
      ),
    )
    .orderBy(desc(orderMessages.createdAt), desc(orderMessages.id))
    .limit(input.limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.id, createdAt: row.createdAt, row })),
    input.limit,
  );

  return {
    // Query mengambil dari yang terbaru; layar chat membacanya dari atas ke bawah.
    items: page.items.map((entry) => entry.row).reverse(),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

/**
 * Pesan yang **lebih baru** dari satu id — penambal celah setelah kanal tersambung ulang.
 *
 * Kanal tidak menyimpan riwayat: kalau socket putus 30 detik, pesan yang lewat di
 * sela-sela itu tidak akan pernah datang lagi. Karena itu klien mengirim id pesan terakhir
 * yang dipegangnya dan menerima sisanya berurutan. `next_cursor` tidak dipakai di mode ini;
 * kalau `has_more` true, klien mengulang dengan id pesan terakhir dari `data`.
 */
async function messagesAfter(input: {
  orderId: string;
  after: string;
  limit: number;
}): Promise<MessageWindow> {
  const [anchor] = await db
    .select({ createdAt: orderMessages.createdAt, id: orderMessages.id })
    .from(orderMessages)
    .where(and(eq(orderMessages.orderId, input.orderId), eq(orderMessages.id, input.after)))
    .limit(1);

  // Klien memegang id yang sudah tidak ada (database di-seed ulang, dsb). Menjawab dengan
  // jendela terbaru lebih berguna daripada membalas error untuk id yang tidak salah.
  if (!anchor) {
    return latestMessages({ orderId: input.orderId, cursor: undefined, limit: input.limit });
  }

  const rows = await db
    .select()
    .from(orderMessages)
    .where(
      and(
        eq(orderMessages.orderId, input.orderId),
        or(
          gt(orderMessages.createdAt, anchor.createdAt),
          and(eq(orderMessages.createdAt, anchor.createdAt), gt(orderMessages.id, anchor.id)),
        ),
      ),
    )
    .orderBy(asc(orderMessages.createdAt), asc(orderMessages.id))
    .limit(input.limit + 1);

  const hasMore = rows.length > input.limit;

  return {
    items: hasMore ? rows.slice(0, input.limit) : rows,
    hasMore,
    nextCursor: null,
  };
}

/**
 * Menandai pesan lawan bicara yang ikut terambil sebagai sudah dibaca.
 *
 * Membaca = mengambil daftar: layar chat memuat pesan saat dibuka, jadi tidak ada aksi
 * \"tandai dibaca\" terpisah yang bisa terlupa klien. Pesannya sendiri di-`update` hanya
 * kalau masih `read_at IS NULL` sehingga pengambilan berulang tidak menulis apa-apa —
 * penting karena fungsi ini dipanggil setiap kali klien membuka/menyegarkan layar.
 */
async function markMessagesRead(input: {
  order: ChatOrder;
  viewer: ChatViewer;
  items: OrderMessageRow[];
}): Promise<OrderMessageRow[]> {
  const unread = input.items.filter(
    (row) => row.senderRole !== input.viewer.role && row.readAt === null,
  );

  if (unread.length === 0) return input.items;

  const readAt = new Date();

  await db
    .update(orderMessages)
    .set({ readAt })
    .where(
      and(
        inArray(
          orderMessages.id,
          unread.map((row) => row.id),
        ),
        isNull(orderMessages.readAt),
      ),
    );

  // Pesan terbaru yang dibaca ada di ujung daftar (items selalu lama → baru).
  const latest = unread[unread.length - 1] as OrderMessageRow;

  await publishOrderEvent({
    type: 'chat.read',
    order_id: input.order.id,
    reader: input.viewer.role,
    last_read_message_id: latest.id,
    read_at: readAt.toISOString(),
    at: readAt.toISOString(),
  });

  const readIds = new Set(unread.map((row) => row.id));

  return input.items.map((row) => (readIds.has(row.id) ? { ...row, readAt } : row));
}

export interface ChatMessagePage {
  items: ChatMessageDTO[];
  hasMore: boolean;
  nextCursor: string | null;
}

/**
 * Snapshot percakapan — dipanggil saat layar chat dibuka dan setiap kanal tersambung
 * (termasuk setelah putus), bukan berkala. Riwayat selalu bisa dibaca, termasuk setelah
 * perjalanan selesai; hanya menulis yang ditutup (lihat `sendOrderMessage`).
 */
export async function listOrderMessages(input: {
  orderId: string;
  viewer: ChatViewer;
  cursor?: string | undefined;
  after?: string | undefined;
  limit?: string | number | undefined;
}): Promise<ChatMessagePage> {
  const order = await loadChatOrder(input.orderId, input.viewer);
  const limit = clampLimit(input.limit ?? CHAT_WINDOW_LIMIT);

  const window = input.after
    ? await messagesAfter({ orderId: order.id, after: input.after, limit })
    : await latestMessages({ orderId: order.id, cursor: input.cursor, limit });

  const items = await markMessagesRead({ order, viewer: input.viewer, items: window.items });

  return {
    items: items.map((row) => toChatMessageDTO(row, senderNameIn(order, row.senderRole))),
    hasMore: window.hasMore,
    nextCursor: window.nextCursor,
  };
}

/**
 * Mengirim satu pesan dan menyiarkannya ke kanal order.
 *
 * Dua syarat yang dijaga di sini, bukan di klien: percakapan hanya ada setelah order punya
 * driver (`ORDER_DRIVER_NOT_ASSIGNED`) dan hanya selama perjalanan belum berakhir
 * (`CHAT_CLOSED`). Urutannya penting — "order sudah dibatalkan" lebih menjelaskan daripada
 * "belum ada driver" ketika keduanya berlaku — dan keduanya dicek **sebelum** rate limit
 * supaya percobaan yang memang tidak sah tidak ikut memakan kuota.
 */
export async function sendOrderMessage(input: {
  orderId: string;
  viewer: ChatViewer;
  body: string;
}): Promise<ChatMessageDTO> {
  const order = await loadChatOrder(input.orderId, input.viewer);

  if (!chatIsWritable(order.status)) {
    throw conflict('CHAT_CLOSED', 'Percakapan sudah ditutup karena perjalanan sudah selesai.');
  }

  if (!order.driverId) {
    throw conflict('ORDER_DRIVER_NOT_ASSIGNED', 'Chat tersedia setelah driver mengambil order.');
  }

  await enforceRateLimit({
    bucket: `chat:send:${order.id}:${input.viewer.role}:${input.viewer.id}`,
    limit: CHAT_SEND_LIMIT,
    windowSeconds: CHAT_SEND_WINDOW_SECONDS,
  });

  const now = new Date();
  const rows = await db
    .insert(orderMessages)
    .values({
      orderId: order.id,
      senderRole: input.viewer.role,
      senderId: input.viewer.id,
      body: input.body,
      createdAt: now,
    })
    .returning();

  const row = rows[0];
  if (!row) throw new AppError('INTERNAL_ERROR', 500, 'Pesan gagal disimpan.');

  const message = toChatMessageDTO(row, senderNameIn(order, row.senderRole));

  // Pengirim juga menerima eventnya sendiri (kanal tidak punya konsep \"kecuali pengirim\").
  // Klien memakai `message.id` untuk membuang duplikat — pesan yang sama sudah ia terima
  // sebagai respons POST ini.
  await publishOrderEvent({
    type: 'chat.message',
    order_id: order.id,
    message,
    at: now.toISOString(),
  });

  return message;
}
