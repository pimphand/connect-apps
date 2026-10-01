import { integer, pgTable, text, timestamp, uuid } from 'drizzle-orm/pg-core';

import { staffUsers } from './users';

/**
 * Pengaturan platform yang bisa diubah staf dari dashboard **tanpa deploy ulang**.
 *
 * **Satu baris saja** (`id = 'default'`). Sengaja bukan tabel key-value serbaguna: nilai yang
 * boleh diubah sedikit dan terbatas, dan kolom bertipe membuat nilainya tidak bisa "salah bentuk"
 * di dalam JSON.
 */
export const offerSettings = pgTable('offer_settings', {
  id: text('id').primaryKey(),
  /** Batas radius tawaran order (meter). Satu angka untuk penawaran **dan** penerimaan. */
  radiusMeters: integer('radius_meters').notNull(),
  /** Staf terakhir yang mengubah; `null` untuk nilai bawaan dari migrasi. */
  updatedBy: uuid('updated_by').references(() => staffUsers.id, { onDelete: 'set null' }),
  updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
});
