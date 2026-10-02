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
  /** Jendela tawaran sebelum dianggap kedaluwarsa (detik), mis. 15. */
  offerWindowSeconds: integer('offer_window_seconds').notNull().default(15),
  /** Jumlah driver per gelombang (K). */
  offerWaveSize: integer('offer_wave_size').notNull().default(3),
  /** Batas jumlah gelombang sebelum jatuh ke fallback siaran radius. */
  maxWaves: integer('max_waves').notNull().default(4),
  /** Batas total waktu tawaran terarah (detik) sebelum fallback. */
  offerTotalDeadlineSeconds: integer('offer_total_deadline_seconds').notNull().default(60),
  /** Lebar satu tingkat (tier) jarak dalam meter. */
  distanceTierMeters: integer('distance_tier_meters').notNull().default(500),
  /** Penalti skor ×10 saat driver tidak merespons dalam jendela (0,5 → 5). */
  penaltySilentX10: integer('penalty_silent_x10').notNull().default(5),
  /** Penalti skor ×10 saat driver menolak eksplisit (1,0 → 10). */
  penaltyDeclineX10: integer('penalty_decline_x10').notNull().default(10),
  /** Penalti skor ×10 saat driver membatalkan order yang sudah diterima (5,0 → 50). */
  penaltyCancelX10: integer('penalty_cancel_x10').notNull().default(50),
  /** Pemulihan skor ×10 per menit sejak penalti terakhir (0,1 → 1). */
  scoreRecoveryPerMinuteX10: integer('score_recovery_per_minute_x10').notNull().default(1),
  /** Bonus skor ×10 per order yang di-ACC lalu selesai (0,5 → 5). */
  scoreRecoveryPerOrderX10: integer('score_recovery_per_order_x10').notNull().default(5),
  /** Staf terakhir yang mengubah; `null` untuk nilai bawaan dari migrasi. */
  updatedBy: uuid('updated_by').references(() => staffUsers.id, { onDelete: 'set null' }),
  updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
});
