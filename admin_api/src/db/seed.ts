import { randomUUID } from 'node:crypto';

import { eq, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import {
  driverDocuments,
  drivers,
  orderEvents,
  orderSequences,
  orders,
  users,
  voucherRedemptions,
  vouchers,
} from '@/db/schema';
import { env } from '@/env';
import { hashPassword } from '@/lib/auth/password';
import { distanceMeters } from '@/lib/geo';
import { estimateFare, insertFareConfig } from '@/server/fare.service';
import { validateVoucherForUser } from '@/server/voucher.service';
import { creditWallet, createPaymentForOrder } from '@/server/payment.service';
import { createStaff } from '@/server/staff.service';
import { transitionOrder } from '@/server/order.service';
import { createVoucher } from '@/server/voucher.service';
import type { OrderStatus, PaymentMethodValue, ServiceType } from '@/types/orders';

const DEV_PASSWORD = 'Connect#2026';

const BANDUNG = {
  gedungSate: { address: 'Gedung Sate, Jl. Diponegoro', lat: -6.902481, lng: 107.618813 },
  stasiun: { address: 'Stasiun Bandung, Jl. Kebon Kawung', lat: -6.914744, lng: 107.60111 },
  dago: { address: 'Simpang Dago, Jl. Ir. H. Juanda', lat: -6.885028, lng: 107.613608 },
  riau: { address: 'Jl. Riau, Bandung Wetan', lat: -6.903444, lng: 107.618221 },
  cihampelas: { address: 'Cihampelas Walk, Jl. Cihampelas', lat: -6.895097, lng: 107.604185 },
  pasteur: { address: 'Pasteur Hyper Point, Jl. Dr. Djunjunan', lat: -6.893693, lng: 107.582257 },
} as const;

const TABLES_IN_DELETE_ORDER = [
  'idempotency_keys',
  'rate_limit_hits',
  'login_attempts',
  'order_messages',
  'order_notes',
  'order_events',
  'voucher_redemptions',
  'payments',
  'wallet_ledger',
  'wallets',
  'audit_logs',
  'dashboard_sessions',
  'refresh_tokens',
  'driver_documents',
  'orders',
  'drivers',
  'vouchers',
  'fare_configs',
  'staff_users',
  'users',
] as const;

async function resetDatabase(): Promise<void> {
  for (const table of TABLES_IN_DELETE_ORDER) {
    await db.execute(sql.raw(`DELETE FROM "${table}"`));
  }
}

interface SeedOrderInput {
  customerId: string;
  serviceType: ServiceType;
  paymentMethod: PaymentMethodValue;
  pickup: { address: string; lat: number; lng: number };
  drop: { address: string; lat: number; lng: number };
  code: string;
  createdAt: Date;
  voucherCode?: string;
}

async function insertSeedOrder(input: SeedOrderInput): Promise<string> {
  const distance = distanceMeters(input.pickup, input.drop);
  const baseEstimate = await estimateFare({
    serviceType: input.serviceType,
    distanceMeters: distance,
    discount: 0,
  });

  let voucherId: string | null = null;
  let discount = 0;

  if (input.voucherCode) {
    // Pakai validasi asli supaya data seed tidak pernah menyimpang dari aturan bisnis.
    const application = await validateVoucherForUser({
      code: input.voucherCode,
      userId: input.customerId,
      fare: baseEstimate.total,
    });

    voucherId = application.voucherId;
    discount = application.discount;
  }

  const estimate =
    discount > 0
      ? await estimateFare({ serviceType: input.serviceType, distanceMeters: distance, discount })
      : baseEstimate;

  const orderId = randomUUID();

  await db.insert(orders).values({
    id: orderId,
    code: input.code,
    customerId: input.customerId,
    serviceType: input.serviceType,
    status: 'pending',
    pickupAddress: input.pickup.address,
    pickupLat: input.pickup.lat,
    pickupLng: input.pickup.lng,
    dropAddress: input.drop.address,
    dropLat: input.drop.lat,
    dropLng: input.drop.lng,
    distanceMeters: distance,
    fare: estimate.total + estimate.discount,
    discount: estimate.discount,
    total: estimate.total,
    voucherId,
    paymentMethod: input.paymentMethod,
    createdAt: input.createdAt,
    updatedAt: input.createdAt,
  });

  if (voucherId && discount > 0) {
    await db.insert(voucherRedemptions).values({
      id: randomUUID(),
      voucherId,
      userId: input.customerId,
      orderId,
      discountedAmount: discount,
      createdAt: input.createdAt,
    });

    await db
      .update(vouchers)
      .set({ usedCount: sql`${vouchers.usedCount} + 1`, updatedAt: input.createdAt })
      .where(eq(vouchers.id, voucherId));
  }

  await db.insert(orderEvents).values({
    id: randomUUID(),
    orderId,
    fromStatus: null,
    toStatus: 'pending',
    actorType: 'customer',
    actorId: input.customerId,
    note: 'Order dibuat penumpang',
    createdAt: input.createdAt,
  });

  await createPaymentForOrder({ orderId, method: input.paymentMethod, amount: estimate.total });

  return orderId;
}

async function advanceOrder(orderId: string, statuses: OrderStatus[]): Promise<void> {
  for (const status of statuses) {
    await transitionOrder(
      orderId,
      status,
      { type: 'system', id: null },
      {
        note: 'Dijalankan seed dev',
      },
    );
  }
}

async function main(): Promise<void> {
  if (env.NODE_ENV === 'production') {
    throw new Error('db:seed menolak jalan di produksi.');
  }

  console.log('Mengosongkan tabel dev…');
  await resetDatabase();

  console.log('Menulis konfigurasi tarif…');
  const now = new Date();
  for (const config of [
    { service: 'ojek' as ServiceType, base: 5000, perKm: 2500, min: 8000, platform: 1000 },
    { service: 'motor' as ServiceType, base: 6000, perKm: 3000, min: 10000, platform: 1500 },
    { service: 'car' as ServiceType, base: 10000, perKm: 5000, min: 15000, platform: 2000 },
  ]) {
    await insertFareConfig({
      serviceType: config.service,
      baseFare: config.base,
      perKm: config.perKm,
      minFare: config.min,
      platformFee: config.platform,
      effectiveFrom: new Date(now.getTime() - 30 * 24 * 60 * 60 * 1000),
    });
  }

  console.log('Membuat akun staff…');
  const staffSeeds = [
    { name: 'Rani Admin', email: 'admin@connect.id', role: 'admin' as const },
    { name: 'Budi Ops', email: 'ops@connect.id', role: 'ops' as const },
    { name: 'Sari Finance', email: 'finance@connect.id', role: 'finance' as const },
    { name: 'Toni Support', email: 'support@connect.id', role: 'support' as const },
  ];
  for (const staff of staffSeeds) {
    await createStaff({ ...staff, password: DEV_PASSWORD });
  }

  console.log('Membuat penumpang dan saldo…');
  const customerSeeds = [
    { name: 'Ayu Lestari', email: 'ayu@example.com', phone: '081234567801', topup: 150000 },
    { name: 'Dimas Prakoso', email: 'dimas@example.com', phone: '081234567802', topup: 50000 },
    { name: 'Nadia Kusuma', email: 'nadia@example.com', phone: '081234567803', topup: 0 },
  ];

  const customers: { id: string; name: string }[] = [];
  for (const customer of customerSeeds) {
    const [created] = await db
      .insert(users)
      .values({
        id: randomUUID(),
        name: customer.name,
        email: customer.email,
        phone: customer.phone,
        passwordHash: await hashPassword(DEV_PASSWORD),
        status: 'active',
      })
      .returning({ id: users.id, name: users.name });

    if (!created) throw new Error('Gagal membuat penumpang seed.');

    if (customer.topup > 0) {
      await creditWallet({ userId: created.id, amount: customer.topup, reason: 'topup' });
    }

    customers.push(created);
  }

  const [ayu, dimas, nadia] = customers;
  if (!ayu || !dimas || !nadia) throw new Error('Data penumpang seed tidak lengkap.');

  console.log('Membuat driver dan dokumen…');
  const driverSeeds = [
    {
      name: 'Eko Saputra',
      phone: '081298765401',
      vehicle: 'motor',
      plate: 'D 1234 ABC',
      status: 'active' as const,
      verified: true,
      online: true,
    },
    {
      name: 'Wahyu Hidayat',
      phone: '081298765402',
      vehicle: 'car',
      plate: 'D 5678 DEF',
      status: 'active' as const,
      verified: true,
      online: false,
    },
    {
      name: 'Rizky Pratama',
      phone: '081298765403',
      vehicle: 'motor',
      plate: 'D 9012 GHI',
      status: 'pending' as const,
      verified: false,
      online: false,
    },
    {
      name: 'Joko Susilo',
      phone: '081298765404',
      vehicle: 'motor',
      plate: 'D 3456 JKL',
      status: 'suspended' as const,
      verified: true,
      online: false,
    },
  ];

  const createdDrivers: { id: string; name: string }[] = [];
  for (const driver of driverSeeds) {
    const [created] = await db
      .insert(drivers)
      .values({
        id: randomUUID(),
        name: driver.name,
        phone: driver.phone,
        vehicleType: driver.vehicle,
        plateNumber: driver.plate,
        // Login aplikasi driver (telepon + password) — hash PBKDF2 yang sama.
        passwordHash: await hashPassword(DEV_PASSWORD),
        status: driver.status,
        isOnline: driver.online,
        lastLat: driver.online ? BANDUNG.dago.lat : null,
        lastLng: driver.online ? BANDUNG.dago.lng : null,
        lastSeenAt: driver.online ? new Date() : null,
      })
      .returning({ id: drivers.id, name: drivers.name });

    if (!created) throw new Error('Gagal membuat driver seed.');
    createdDrivers.push(created);

    for (const kind of ['ktp', 'sim', 'stnk'] as const) {
      await db.insert(driverDocuments).values({
        id: randomUUID(),
        driverId: created.id,
        kind,
        fileUrl: `https://storage.example.com/drivers/${created.id}/${kind}.jpg`,
        verifiedAt: driver.verified && driver.status !== 'pending' ? new Date() : null,
        rejectionReason: null,
      });
    }
  }

  const [eko, wahyu] = createdDrivers;
  if (!eko || !wahyu) throw new Error('Data driver seed tidak lengkap.');

  console.log('Membuat voucher…');
  const voucherHemat = await createVoucher({
    code: 'HEMAT20',
    description: 'Potongan Rp20.000 untuk perjalanan minimal Rp30.000',
    type: 'fixed',
    value: 20000,
    maxDiscount: null,
    minFare: 30000,
    quota: 200,
    startsAt: new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000),
    endsAt: new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000),
    isActive: true,
  });

  await createVoucher({
    code: 'AKHIRPEKAN',
    description: 'Diskon 15% khusus akhir pekan, maksimal Rp25.000',
    type: 'percent',
    value: 15,
    maxDiscount: 25000,
    minFare: 25000,
    quota: 100,
    startsAt: new Date(now.getTime() - 2 * 24 * 60 * 60 * 1000),
    endsAt: new Date(now.getTime() + 14 * 24 * 60 * 60 * 1000),
    isActive: true,
  });

  await createVoucher({
    code: 'NATAL2025',
    description: 'Promo lama yang sudah berakhir',
    type: 'fixed',
    value: 15000,
    maxDiscount: null,
    minFare: 0,
    quota: 50,
    startsAt: new Date(now.getTime() - 400 * 24 * 60 * 60 * 1000),
    endsAt: new Date(now.getTime() - 300 * 24 * 60 * 60 * 1000),
    isActive: false,
  });

  console.log('Membuat order contoh…');
  const hour = 60 * 60 * 1000;
  const year = now.getFullYear();

  const orderSelesai = await insertSeedOrder({
    customerId: ayu.id,
    serviceType: 'car',
    paymentMethod: 'connectpay',
    // Rute cukup panjang supaya fare ≥ min_fare HEMAT20 (Rp30.000):
    // pasteur → riau ≈ 4,1 km → fare Rp32.575 (pasteur → dago hanya Rp29.965).
    pickup: BANDUNG.pasteur,
    drop: BANDUNG.riau,
    code: `ORD-${year}-0001`,
    createdAt: new Date(now.getTime() - 5 * hour),
    voucherCode: voucherHemat.code,
  });
  await db
    .update(orders)
    .set({ driverId: wahyu.id })
    .where(sql`${orders.id} = ${orderSelesai}`);

  await advanceOrder(orderSelesai, [
    'searching_driver',
    'driver_assigned',
    'driver_arriving',
    'driver_arrived',
    'trip_started',
    'completed',
  ]);

  const orderBerjalan = await insertSeedOrder({
    customerId: dimas.id,
    serviceType: 'car',
    paymentMethod: 'cash',
    pickup: BANDUNG.stasiun,
    drop: BANDUNG.pasteur,
    code: `ORD-${year}-0002`,
    createdAt: new Date(now.getTime() - 2 * hour),
  });
  await db
    .update(orders)
    .set({ driverId: wahyu.id })
    .where(sql`${orders.id} = ${orderBerjalan}`);
  await advanceOrder(orderBerjalan, [
    'searching_driver',
    'driver_assigned',
    'driver_arriving',
    'driver_arrived',
    'trip_started',
  ]);

  const orderTunggu = await insertSeedOrder({
    customerId: nadia.id,
    serviceType: 'ojek',
    paymentMethod: 'cash',
    pickup: BANDUNG.cihampelas,
    drop: BANDUNG.riau,
    code: `ORD-${year}-0003`,
    createdAt: new Date(now.getTime() - 40 * 60 * 1000),
  });
  await advanceOrder(orderTunggu, ['searching_driver']);

  const orderBatal = await insertSeedOrder({
    customerId: ayu.id,
    serviceType: 'motor',
    paymentMethod: 'cash',
    pickup: BANDUNG.riau,
    drop: BANDUNG.cihampelas,
    code: `ORD-${year}-0004`,
    createdAt: new Date(now.getTime() - 26 * hour),
  });
  await advanceOrder(orderBatal, ['searching_driver']);
  await transitionOrder(
    orderBatal,
    'cancelled',
    { type: 'ops', id: null },
    {
      cancelReason: 'Penumpang tidak bisa dihubungi setelah 3 kali percobaan',
    },
  );

  const orderMenungguDriver = await insertSeedOrder({
    customerId: dimas.id,
    serviceType: 'motor',
    paymentMethod: 'cash',
    pickup: BANDUNG.dago,
    drop: BANDUNG.gedungSate,
    code: `ORD-${year}-0005`,
    createdAt: new Date(now.getTime() - 12 * 60 * 1000),
  });
  await db
    .update(orders)
    .set({ driverId: eko.id })
    .where(sql`${orders.id} = ${orderMenungguDriver}`);

  // Samakan penomoran dengan kode yang ditulis langsung di atas: tanpa ini,
  // order baru dari aplikasi bisa memakai nomor yang sudah dipakai seed.
  await db
    .insert(orderSequences)
    .values({ year, lastNumber: 5 })
    .onConflictDoUpdate({
      target: orderSequences.year,
      set: { lastNumber: sql`GREATEST(${orderSequences.lastNumber}, 5)`, updatedAt: now },
    });

  console.log('\nSeed selesai. Akun dashboard (password sama untuk semua):');
  for (const staff of staffSeeds) {
    console.log(`  ${staff.role.padEnd(8)} ${staff.email}  ${DEV_PASSWORD}`);
  }
  console.log('\nAkun penumpang aplikasi mobile:');
  for (const customer of customerSeeds) {
    console.log(`  ${customer.email}  ${DEV_PASSWORD}`);
  }
  console.log('\nVoucher contoh: HEMAT20 (aktif), AKHIRPEKAN (aktif), NATAL2025 (kedaluwarsa)');
  console.log('\nAkun aplikasi driver (password sama untuk semua):');
  for (const driver of driverSeeds) {
    console.log(`  ${driver.plate.padEnd(10)} ${driver.phone}  (${driver.status})`);
  }
}

main()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error('Seed gagal:', error);
    process.exit(1);
  });
