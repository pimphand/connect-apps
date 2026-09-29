import { bigint, index, pgTable, text, timestamp, uniqueIndex, uuid } from 'drizzle-orm/pg-core';

import { drivers } from './drivers';
import { orders } from './orders';

/**
 * Saldo driver.
 *
 * Terpisah dari `wallets` (dompet penumpang) karena driver adalah entitas sendiri
 * (`drivers`), bukan `users` — dompet penumpang melekat pada akun pengguna, sedangkan
 * penghasilan driver melekat pada akun driver. Strukturnya sengaja dibuat kembar
 * dengan `wallets`/`wallet_ledger` supaya aturan uangnya sama: saldo + ledger
 * append-only, tidak ada perhitungan uang yang hanya hidup di UI.
 */
export const driverWallets = pgTable(
  'driver_wallets',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    driverId: uuid('driver_id')
      .notNull()
      .references(() => drivers.id, { onDelete: 'cascade' }),
    balance: bigint('balance', { mode: 'number' }).notNull().default(0),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [uniqueIndex('driver_wallets_driver_idx').on(t.driverId)],
);

/**
 * Riwayat mutasi saldo driver (append-only), satu baris per perubahan.
 *
 * Indeks unik `(ref_order_id, reason)` adalah **kunci idempotensi penyelesaian order**:
 * satu order hanya bisa menghasilkan satu baris `trip_earning` dan satu baris
 * `platform_fee`. Dengan begitu penyelesaian yang terpanggil dua kali (retry, tombol
 * dobel, race dua request) tidak pernah memotong/menambah saldo dua kali — penjagaan
 * ada di database, bukan di urutan kode. Postgres mengizinkan banyak `NULL` pada
 * kolom yang diindeks unik, jadi mutasi tanpa order (top up manual) tidak terhalang.
 */
export const driverLedger = pgTable(
  'driver_ledger',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    driverWalletId: uuid('driver_wallet_id')
      .notNull()
      .references(() => driverWallets.id, { onDelete: 'restrict' }),
    delta: bigint('delta', { mode: 'number' }).notNull(),
    reason: text('reason').notNull(),
    refOrderId: uuid('ref_order_id').references(() => orders.id, { onDelete: 'set null' }),
    balanceAfter: bigint('balance_after', { mode: 'number' }).notNull(),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    index('driver_ledger_wallet_idx').on(t.driverWalletId, t.createdAt),
    uniqueIndex('driver_ledger_order_reason_idx').on(t.refOrderId, t.reason),
  ],
);
