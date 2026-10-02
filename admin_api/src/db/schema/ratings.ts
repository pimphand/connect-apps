import { sql } from 'drizzle-orm';
import { check, index, integer, pgTable, text, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core';

import { drivers } from './drivers';
import { orders } from './orders';
import { users } from './users';

/**
 * Penilaian penumpang terhadap driver, satu baris per order.
 *
 * - `stars` dijaga `check 1..5` di basis data, bukan hanya di Zod: aturan "min 1, max 5"
 *   harus tetap benar walau ada jalur tulis lain di masa depan.
 * - `order_id` **unique**: inilah penjaga utama "satu penilaian per order", tahan balapan
 *   (dua POST bersamaan → satu lolos, satu kena 409).
 * - `driver_id` nullable dengan `on delete set null` supaya menghapus driver tidak
 *   menghapus riwayat penilaiannya; baris tanpa driver tetap utuh lewat `order_id`/`customer_id`.
 *   Rata-rata hanya dihitung dari baris yang masih punya `driver_id`.
 * - `driver_id`/`customer_id` sengaja didenormalisasi (tidak hanya lewat `orders`) supaya
 *   agregat rata-rata tidak perlu join ke `orders`.
 */
export const orderRatings = pgTable(
  'order_ratings',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    orderId: uuid('order_id')
      .notNull()
      .references(() => orders.id, { onDelete: 'cascade' }),
    driverId: uuid('driver_id').references(() => drivers.id, { onDelete: 'set null' }),
    customerId: uuid('customer_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    stars: integer('stars').notNull(),
    comment: text('comment'),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    uniqueIndex('order_ratings_order_idx').on(t.orderId),
    index('order_ratings_driver_idx').on(t.driverId),
    check('order_ratings_stars_check', sql`${t.stars} between 1 and 5`),
  ],
);
