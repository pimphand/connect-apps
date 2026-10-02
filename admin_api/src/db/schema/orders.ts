import {
  bigint,
  doublePrecision,
  index,
  integer,
  jsonb,
  pgEnum,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';

import { ACTOR_TYPES, ORDER_STATUSES, PAYMENT_METHODS } from '@/types/orders';
import type { StoredOrderRoute } from '@/types/routes';

import { drivers } from './drivers';
import { staffUsers, users } from './users';
import { vouchers } from './vouchers';

/** Nilai enum harus identik dengan OrderStatus di aplikasi Flutter customer. */
export const orderStatus = pgEnum('order_status', ORDER_STATUSES);

export const actorType = pgEnum('actor_type', ACTOR_TYPES);

export const paymentMethod = pgEnum('payment_method', PAYMENT_METHODS);

export const orders = pgTable(
  'orders',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    code: text('code').notNull(),
    customerId: uuid('customer_id')
      .notNull()
      .references(() => users.id, { onDelete: 'restrict' }),
    driverId: uuid('driver_id').references(() => drivers.id, { onDelete: 'set null' }),
    serviceType: text('service_type').notNull(),
    status: orderStatus('status').notNull().default('pending'),
    pickupAddress: text('pickup_address').notNull(),
    pickupLat: doublePrecision('pickup_lat').notNull(),
    pickupLng: doublePrecision('pickup_lng').notNull(),
    dropAddress: text('drop_address').notNull(),
    dropLat: doublePrecision('drop_lat').notNull(),
    dropLng: doublePrecision('drop_lng').notNull(),
    distanceMeters: integer('distance_meters').notNull(),
    fare: bigint('fare', { mode: 'number' }).notNull(),
    discount: bigint('discount', { mode: 'number' }).notNull().default(0),
    total: bigint('total', { mode: 'number' }).notNull(),
    voucherId: uuid('voucher_id').references(() => vouchers.id, { onDelete: 'set null' }),
    paymentMethod: paymentMethod('payment_method').notNull(),
    /**
     * Geometri rute yang dibekukan per leg (lihat docs/route_tracking_flow.md):
     * `pickup_route` = titik awal driver → titik jemput (dihitung saat order di-ACC),
     * `drop_route` = titik jemput → titik tujuan. Disimpan supaya peta driver dan
     * penumpang memakai garis yang sama dan penyedia rute tidak dipanggil berulang.
     */
    pickupRoute: jsonb('pickup_route').$type<StoredOrderRoute | null>(),
    dropRoute: jsonb('drop_route').$type<StoredOrderRoute | null>(),
    /**
     * Halaman pembayaran Midtrans untuk order ini (`redirect_url` dari Snap).
     *
     * Disimpan per order — bukan dibuat ulang tiap kali dibuka — supaya staf bisa mengirim
     * tautan yang sama ke penumpang, dan supaya tautan yang sudah kedaluwarsa tidak diam-diam
     * diganti tanpa jejak. Nilainya **hanya dibaca dashboard**; sengaja tidak ikut
     * `OrderDetailDTO` yang dipakai aplikasi penumpang/driver.
     */
    paymentUrl: text('payment_url'),
    cancelReason: text('cancel_reason'),
    cancelledBy: text('cancelled_by'),
    cancelledAt: timestamp('cancelled_at', { withTimezone: true }),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [
    index('orders_status_created_idx').on(t.status, t.createdAt),
    index('orders_customer_idx').on(t.customerId, t.createdAt),
    index('orders_driver_idx').on(t.driverId, t.createdAt),
    uniqueIndex('orders_code_idx').on(t.code),
  ],
);

export const orderEvents = pgTable(
  'order_events',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    orderId: uuid('order_id')
      .notNull()
      .references(() => orders.id, { onDelete: 'cascade' }),
    fromStatus: orderStatus('from_status'),
    toStatus: orderStatus('to_status').notNull(),
    actorType: actorType('actor_type').notNull(),
    actorId: uuid('actor_id'),
    note: text('note'),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [index('order_events_order_idx').on(t.orderId, t.createdAt)],
);

export const orderNotes = pgTable(
  'order_notes',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    orderId: uuid('order_id')
      .notNull()
      .references(() => orders.id, { onDelete: 'cascade' }),
    staffUserId: uuid('staff_user_id')
      .notNull()
      .references(() => staffUsers.id, { onDelete: 'restrict' }),
    body: text('body').notNull(),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [index('order_notes_order_idx').on(t.orderId, t.createdAt)],
);

/**
 * Penomoran kode order per tahun. Tabel terpisah supaya alokasi nomor atomic
 * (upsert + increment) tanpa perlu retry saat dua order dibuat bersamaan.
 */
export const orderSequences = pgTable('order_sequences', {
  year: integer('year').primaryKey(),
  lastNumber: integer('last_number').notNull().default(0),
  updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
});

export const fareConfigs = pgTable(
  'fare_configs',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    serviceType: text('service_type').notNull(),
    baseFare: bigint('base_fare', { mode: 'number' }).notNull(),
    perKm: bigint('per_km', { mode: 'number' }).notNull(),
    minFare: bigint('min_fare', { mode: 'number' }).notNull(),
    platformFee: bigint('platform_fee', { mode: 'number' }).notNull(),
    effectiveFrom: timestamp('effective_from', { withTimezone: true }).notNull(),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [index('fare_configs_service_idx').on(t.serviceType, t.effectiveFrom)],
);
