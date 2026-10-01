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

/**
 * Satu niat top up driver di payment gateway.
 *
 * Baris ini adalah **sumber kebenaran idempotensi top up**. Ledger tidak bisa dipakai untuk
 * itu: indeks uniknya `(ref_order_id, reason)`, dan top up tidak punya order — Postgres
 * mengizinkan banyak `NULL`, jadi dua notifikasi untuk niat yang sama akan sama-sama lolos.
 * Karena itu perpindahan status di sini yang mengklaim pemrosesan: hanya satu pemanggil yang
 * bisa mengubah `pending` → `paid`, dan hanya pemanggil itu yang menyentuh saldo.
 *
 * `id` sengaja dipakai sebagai `order_id` di gateway (uuid unik per niat), sehingga notifikasi
 * yang datang kembali bisa dicocokkan tanpa tabel pemetaan tambahan.
 */
export const driverTopupIntents = pgTable(
  'driver_topup_intents',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    driverId: uuid('driver_id')
      .notNull()
      .references(() => drivers.id, { onDelete: 'cascade' }),
    amount: bigint('amount', { mode: 'number' }).notNull(),
    /** `pending` → `paid` | `expired` | `failed`; tidak ada jalan kembali ke `pending`. */
    status: text('status').notNull().default('pending'),
    provider: text('provider').notNull(),
    /** Id transaksi di gateway (mis. Snap token), untuk penelusuran di dashboard penyedia. */
    providerRef: text('provider_ref'),
    /** Halaman pembayaran yang dibuka aplikasi driver. */
    paymentUrl: text('payment_url'),
    expiresAt: timestamp('expires_at', { withTimezone: true }),
    paidAt: timestamp('paid_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    index('driver_topup_driver_idx').on(t.driverId, t.createdAt),
    index('driver_topup_status_idx').on(t.status),
  ],
);
