import { beforeEach, describe, expect, it, vi } from 'vitest';

import type { SQL } from 'drizzle-orm';
import { PgDialect } from 'drizzle-orm/pg-core';

vi.mock('@/db/client', async () => {
  const { fakeDb } = await import('./support/fake-db');
  return {
    db: fakeDb,
    runWithDatabase: async (_env: unknown, fn: () => unknown) => fn(),
  };
});

vi.mock('@/realtime/publish', () => ({
  publishOrderEvent: vi.fn(async () => undefined),
  clearOrderOfferDeadline: vi.fn(async () => undefined),
}));

vi.mock('@/server/request-feed.service', () => ({
  publishOrderOfferAvailable: vi.fn(async () => undefined),
  publishOrderOfferRemoved: vi.fn(async () => undefined),
  publishOrderOfferRemovedForDriver: vi.fn(async () => undefined),
  publishRequestAvailable: vi.fn(async () => undefined),
  publishRequestRemoved: vi.fn(async () => undefined),
}));

vi.mock('@/server/driver-greeting.service', () => ({
  sendDriverGreetingMessage: vi.fn(async () => undefined),
}));

vi.mock('@/server/route.service', () => ({
  warmOrderRoute: vi.fn(async () => undefined),
}));

import { enqueueDbResults, fakeDbQueries, fakeDbWhereClauses, resetFakeDb } from './support/fake-db';

import { listAvailableOrdersForDriver } from '@/server/order.service';

const NOW = new Date('2026-10-08T04:00:00.000Z');

/** Posisi pemanggil; titik jemput [near] sengaja diletakkan persis di sini (0 meter). */
const AT_PICKUP = { lat: -6.9175, lng: 107.6191 };
const RADIUS = 3000;

function orderRow(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'ord_1',
    code: 'ORD-2026-0001',
    customerId: 'usr_1',
    driverId: null,
    serviceType: 'ojek',
    status: 'pending',
    pickupAddress: 'Titik jemput',
    pickupLat: AT_PICKUP.lat,
    pickupLng: AT_PICKUP.lng,
    dropAddress: 'Titik tujuan',
    dropLat: -6.9271,
    dropLng: 107.633,
    distanceMeters: 1869,
    fare: 20_000,
    discount: 0,
    total: 20_000,
    voucherId: null,
    paymentMethod: 'cash',
    pickupRoute: null,
    dropRoute: null,
    paymentUrl: null,
    cancelReason: null,
    cancelledBy: null,
    cancelledAt: null,
    createdAt: NOW,
    updatedAt: NOW,
    ...overrides,
  };
}

/** Satu baris hasil `orderListQuery()` (join orders + users + drivers + vouchers). */
function joinRow(order: Record<string, unknown>): Record<string, unknown> {
  return {
    order,
    customer: { id: 'usr_1', name: 'Budi Santoso', phone: '0812000000' },
    driver: null,
    voucherCode: null,
  };
}

function driverCall(input: Record<string, unknown> = {}) {
  return listAvailableOrdersForDriver({
    driverId: 'drv_1',
    lat: AT_PICKUP.lat,
    lng: AT_PICKUP.lng,
    radiusMeters: RADIUS,
    limit: 10,
    ...input,
  });
}

describe('listAvailableOrdersForDriver (snapshot daftar tawaran)', () => {
  beforeEach(() => {
    resetFakeDb();
  });

  it('menampilkan tawaran yang masih hidup untuk penerimanya, lengkap dengan expires_at', async () => {
    enqueueDbResults(
      [{ vehicleType: 'motor' }],
      [joinRow(orderRow())],
      // Baris `offered` yang belum lewat → jendelanya ikut dikirim ke klien.
      [{ orderId: 'ord_1', expiresAt: new Date('2026-10-08T04:00:15.000Z') }],
    );

    const page = await driverCall();

    expect(page.items).toHaveLength(1);
    const [live] = page.items;
    expect(live?.expires_at).toBe('2026-10-08T04:00:15.000Z');
    expect(live?.distance_to_pickup_meters).toBe(0);
    // Empat `select` tercatat: kendaraan driver, kandidat order, subquery klausa pengecualian
    // (`exists` — dibangun saat menyusun `where`, bukan dijalankan terpisah), dan jendela
    // tawaran yang masih berlaku. Antrean hasilnya tetap tiga, sesuai tiga query yang di-await.
    expect(fakeDbQueries().filter((query) => query.op === 'select')).toHaveLength(4);
  });

  it('order yang belum pernah ditawari tetap tampil tanpa jendela (expires_at null)', async () => {
    enqueueDbResults(
      [{ vehicleType: 'motor' }],
      [joinRow(orderRow())],
      // Tidak ada baris tawaran yang masih berlaku untuk driver ini.
      [],
    );

    const page = await driverCall();

    expect(page.items).toHaveLength(1);
    expect(page.items[0]?.expires_at).toBeNull();
  });

  it('menyaring radius, mengurutkan jarak, dan membatasi halaman', async () => {
    enqueueDbResults(
      [{ vehicleType: 'motor' }],
      [
        // Sengaja tidak urut: yang jauh dulu, supaya pengurutan oleh jarak yang menentukan.
        joinRow(orderRow({ id: 'ord_far', pickupLat: -7.5, pickupLng: 110.0 })),
        joinRow(orderRow({ id: 'ord_mid', pickupLat: -6.9225, pickupLng: 107.6191 })),
        joinRow(orderRow({ id: 'ord_near' })),
      ],
      [],
    );

    const page = await driverCall({ limit: 10 });

    // Order di luar radius gugur; sisanya menaik menurut jarak ke titik jemput.
    expect(page.items.map((item) => item.id)).toEqual(['ord_near', 'ord_mid']);
    expect(page.hasMore).toBe(false);

    resetFakeDb();
    enqueueDbResults(
      [{ vehicleType: 'motor' }],
      [
        joinRow(orderRow({ id: 'ord_far', pickupLat: -7.5, pickupLng: 110.0 })),
        joinRow(orderRow({ id: 'ord_mid', pickupLat: -6.9225, pickupLng: 107.6191 })),
        joinRow(orderRow({ id: 'ord_near' })),
      ],
      [],
    );

    const limited = await driverCall({ limit: 1 });

    expect(limited.items.map((item) => item.id)).toEqual(['ord_near']);
    expect(limited.hasMore).toBe(true);
  });

  it('tanpa posisi yang diketahui, daftar tetap kosong (jarak null di luar radius)', async () => {
    enqueueDbResults(
      [{ vehicleType: 'motor' }],
      [joinRow(orderRow())],
      [{ orderId: 'ord_1', expiresAt: new Date('2026-10-08T04:00:15.000Z') }],
    );

    const page = await driverCall({ lat: undefined, lng: undefined });

    expect(page.items).toEqual([]);
    expect(page.hasMore).toBe(false);
  });

  it('klausa eksklusi adalah NOT EXISTS baris `declined` — tertukar menjadi exists membuat seluruh order terbuang', async () => {
    enqueueDbResults(
      [{ vehicleType: 'motor' }],
      [joinRow(orderRow())],
      [],
    );

    await driverCall();

    // Tiruan tidak mengeksekusi SQL, jadi operatornya diperiksa lewat SQL yang dihasilkan.
    const rendered = fakeDbWhereClauses().map((clause) => {
      const query = new PgDialect().sqlToQuery(clause as SQL);
      return { sql: query.sql, params: query.params as unknown[] };
    });

    // Klausa luar snapshot = yang memuat `not exists`; subquerynya sendiri adalah klausa
    // `where` kedua (dibangun lebih dulu saat argumen luar dievaluasi).
    const outer = rendered.find((clause) => clause.sql.includes('not exists'));
    expect(outer, 'klausa eksklusi harus berupa NOT EXISTS').toBeDefined();

    const sub = rendered.find((clause) => clause.sql.includes('"order_offers"."order_id"'));
    expect(sub, 'subquery harus menunjuk order_offers yang berkorelasi dengan orders').toBeDefined();
    expect(sub?.sql).toContain('"order_offers"."order_id" = "orders"."id"');
    expect(sub?.params).toContain('declined');

    // Klausa jendela tawaran tetap menyaring status `offered` yang belum lewat.
    const live = rendered.at(-1);
    expect(live?.params).toContain('offered');
  });

  it('pemanggil internal tanpa driverId tidak menanyakan kendaraan maupun jendela tawaran', async () => {
    enqueueDbResults([joinRow(orderRow())]);

    const page = await listAvailableOrdersForDriver({
      lat: AT_PICKUP.lat,
      lng: AT_PICKUP.lng,
      radiusMeters: RADIUS,
      limit: 10,
    });

    expect(page.items).toHaveLength(1);
    expect(page.items[0]?.expires_at).toBeNull();
    expect(fakeDbQueries().filter((query) => query.op === 'select')).toHaveLength(1);
  });
});
