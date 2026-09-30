import { index, integer, pgEnum, pgTable, text, timestamp, uuid } from 'drizzle-orm/pg-core';

import { CHAT_SENDER_ROLES } from '@/types/chat';

import { orders } from './orders';

export const chatSenderRole = pgEnum('chat_sender_role', CHAT_SENDER_ROLES);

/**
 * Pesan chat antara penumpang dan driver **per order**.
 *
 * Kenapa per order, bukan per pasangan pengguna: percakapan ini selalu tentang satu
 * perjalanan (titik jemput, \"saya di depan gedung\", \"tolong tunggu 2 menit\"), jadi
 * riwayatnya hidup dan mati bersama order tersebut — `onDelete: cascade` punya arti
 * bisnis, bukan sekadar kebersihan data.
 *
 * `sender_id` tidak diberi foreign key karena polimorfik (id penumpang **atau** id
 * driver). Pola yang sama sudah dipakai `order_events.actor_id`; arahnya dijaga
 * `sender_role`, dan integritasnya dijaga di service (kedua id selalu berasal dari order
 * yang bersangkutan).
 */
export const orderMessages = pgTable(
  'order_messages',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    orderId: uuid('order_id')
      .notNull()
      .references(() => orders.id, { onDelete: 'cascade' }),
    senderRole: chatSenderRole('sender_role').notNull(),
    senderId: uuid('sender_id').notNull(),
    /** Isi teks; **string kosong** untuk pesan gambar (lihat `imageKey` di bawah). */
    body: text('body').notNull(),
    /**
     * Kunci objek gambar di R2, mis. `chat/{order_id}/{uuid}.webp`. Null = pesan teks.
     *
     * Yang disimpan adalah **kunci**, bukan URL: alamat publik bucket bisa berganti
     * (r2.dev ↔ custom domain) tanpa perlu menulis ulang seluruh riwayat percakapan,
     * dan baris di tabel ini tidak pernah menunjuk ke dua tempat sekaligus.
     */
    imageKey: text('image_key'),
    /** Dimensi + format **hasil pembacaan server** dari header berkas, bukan klaim klien. */
    imageMime: text('image_mime'),
    imageWidth: integer('image_width'),
    imageHeight: integer('image_height'),
    imageBytes: integer('image_bytes'),
    /** Diset saat pihak lawan membaca; dipakai untuk tanda \"sudah dibaca\" pengirim. */
    readAt: timestamp('read_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    // Urutan baca selalu (order, waktu, id): id ikut masuk supaya urutannya stabil
    // walau dua pesan punya created_at identik — sama seperti cursor paginasi lain.
    index('order_messages_order_idx').on(t.orderId, t.createdAt, t.id),
    // Untuk menghitung/menandai pesan yang belum dibaca dalam satu order.
    index('order_messages_unread_idx').on(t.orderId, t.readAt),
  ],
);
