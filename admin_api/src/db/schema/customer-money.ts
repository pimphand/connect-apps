import { bigint, index, pgTable, text, timestamp, uuid } from 'drizzle-orm/pg-core';

import { users } from './users';

/**
 * Satu niat top up saldo penumpang di payment gateway.
 *
 * Kembar dengan `driver_topup_intents`, tetapi dompetnya **sudah ada**: penumpang memakai
 * `wallets`/`wallet_ledger` (lihat `payments.ts`). Karena itu idempotensinya tetap dari
 * **klaim baris** (`pending` → `paid`), bukan dari ledger — `wallet_ledger` tidak punya indeks
 * unik per `(order, reason)` seperti milik driver, jadi dua notifikasi untuk niat yang sama
 * akan sama-sama lolos kalau tidak diklaim di sini.
 *
 * `id` dipakai sebagai `order_id` di gateway, sehingga notifikasi yang kembali bisa dicocokkan
 * tanpa tabel pemetaan tambahan.
 */
export const customerTopupIntents = pgTable(
  'customer_topup_intents',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    amount: bigint('amount', { mode: 'number' }).notNull(),
    /** `pending` → `paid` | `expired` | `failed`; tidak ada jalan kembali ke `pending`. */
    status: text('status').notNull().default('pending'),
    provider: text('provider').notNull(),
    /** Id transaksi di gateway (mis. Snap token), untuk penelusuran di dashboard penyedia. */
    providerRef: text('provider_ref'),
    /** Halaman pembayaran yang dibuka aplikasi penumpang. */
    paymentUrl: text('payment_url'),
    expiresAt: timestamp('expires_at', { withTimezone: true }),
    paidAt: timestamp('paid_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    index('customer_topup_user_idx').on(t.userId, t.createdAt),
    index('customer_topup_status_idx').on(t.status),
  ],
);
