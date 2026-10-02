import { index, integer, pgEnum, pgTable, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core';

import { drivers } from './drivers';
import { orders } from './orders';

/**
 * Status satu tawaran order ke satu driver (docs/phase3_rating.md §15).
 *
 * `superseded` = tawaran dibatalkan karena order sudah diambil driver lain atau gelombang
 * berganti; ia tidak dihitung sebagai penalti.
 */
export const OFFER_STATUSES = ['offered', 'accepted', 'declined', 'expired', 'superseded'] as const;
export type OfferStatus = (typeof OFFER_STATUSES)[number];

export const offerStatus = pgEnum('offer_status', OFFER_STATUSES);

/**
 * Riwayat tawaran order per driver.
 *
 * Penjaga utamanya:
 * - `unique(order_id, driver_id)` → driver yang sama tidak ditawari dua kali untuk order
 *   yang sama (kandidat gelombang berikutnya disaring dari sini);
 * - `index(driver_id, offered_at)` → rotasi keadilan.
 *
 * **Catatan desain:** "hanya satu gelombang aktif" **tidak** bisa dijaga unique index, karena
 * satu gelombang menulis beberapa baris `offered` sekaligus (K driver untuk order yang sama).
 * Penjaganya ada di kode: `hasActiveOffer()` diperiksa sebelum memulai gelombang baru, dan
 * status tawaran hanya berubah lewat conditional UPDATE (tidak ada penalti ganda).
 */
export const orderOffers = pgTable(
  'order_offers',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    orderId: uuid('order_id')
      .notNull()
      .references(() => orders.id, { onDelete: 'cascade' }),
    driverId: uuid('driver_id')
      .notNull()
      .references(() => drivers.id, { onDelete: 'cascade' }),
    wave: integer('wave').notNull(),
    status: offerStatus('status').notNull().default('offered'),
    offeredAt: timestamp('offered_at', { withTimezone: true }).notNull().defaultNow(),
    expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
    respondedAt: timestamp('responded_at', { withTimezone: true }),
  },
  (t) => [
    uniqueIndex('order_offers_order_driver_idx').on(t.orderId, t.driverId),
    index('order_offers_driver_idx').on(t.driverId, t.offeredAt),
  ],
);
