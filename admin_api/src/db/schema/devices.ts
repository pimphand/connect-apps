import { index, pgEnum, pgTable, text, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core';

import { drivers } from './drivers';

/** Platform perangkat yang bisa menerima notifikasi push. Hanya dua aplikasi mobile ini. */
export const devicePlatform = pgEnum('device_platform', ['android', 'ios']);

/**
 * Perangkat driver yang boleh menerima notifikasi push (butir #3 fase 2).
 *
 * Satu driver bisa punya beberapa baris (ganti ponsel, atau ponsel + tablet), karena itu
 * **token** yang jadi kunci unik, bukan `driver_id`: token Firebase milik satu pemasangan
 * aplikasi, dan satu pemasangan hanya boleh tercatat untuk satu driver. `ON CONFLICT` pada
 * token membuat driver yang login di perangkat yang sebelumnya dipakai driver lain otomatis
 * mengambil alih barisnya, bukan meninggalkan token yang menunjuk ke pemilik lama.
 *
 * Tabel ini **hanya** menyimpan token. Riwayat notifikasi, status baca, dan isi order tidak
 * diduplikasi di sini — sumbernya tetap order dan kanal realtime yang sudah ada.
 */
export const driverDevices = pgTable(
  'driver_devices',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    driverId: uuid('driver_id')
      .notNull()
      .references(() => drivers.id, { onDelete: 'cascade' }),
    /** Token perangkat (FCM registration token). */
    token: text('token').notNull(),
    platform: devicePlatform('platform').notNull(),
    /** Terakhir kali token ini diperbarui oleh aplikasi; dipakai menandai perangkat mati. */
    lastSeenAt: timestamp('last_seen_at', { withTimezone: true }).notNull().defaultNow(),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    uniqueIndex('driver_devices_token_idx').on(t.token),
    index('driver_devices_driver_idx').on(t.driverId),
  ],
);
