import { and, eq, inArray } from 'drizzle-orm';

import { db } from '@/db/client';
import { customerDevices, driverDevices } from '@/db/schema';

/** Platform perangkat driver yang bisa menerima notifikasi push. */
export type DevicePlatformValue = 'android' | 'ios';

export interface DriverDeviceRow {
  driverId: string;
  token: string;
  platform: DevicePlatformValue;
}

/**
 * Mendaftarkan (atau menyegarkan) satu perangkat driver.
 *
 * **Upsert pada token**, bukan insert: token Firebase unik per pemasangan aplikasi, dan kalau
 * ponsel yang sama dipakai driver lain, barisnya harus berpindah pemilik — bukan meninggalkan
 * token yang masih menunjuk driver lama (notifikasi akan salah alamat). `lastSeenAt` ikut
 * diperbarui supaya aplikasi yang mendaftar ulang terlihat segar.
 */
export async function registerDriverDevice(input: {
  driverId: string;
  token: string;
  platform: DevicePlatformValue;
}): Promise<void> {
  const now = new Date();

  await db
    .insert(driverDevices)
    .values({
      driverId: input.driverId,
      token: input.token,
      platform: input.platform,
      lastSeenAt: now,
    })
    .onConflictDoUpdate({
      target: driverDevices.token,
      set: { driverId: input.driverId, platform: input.platform, lastSeenAt: now },
    });
}

/**
 * Mencabut satu perangkat — dipanggil saat driver keluar.
 *
 * Filternya `driver_id` **dan** `token`, bukan token saja: driver tidak boleh bisa mencabut
 * perangkat milik driver lain hanya karena tahu tokennya. Kalau token sudah tidak ada, ini
 * tidak melakukan apa-apa (idempoten) — keluar dua kali bukan kesalahan.
 */
export async function removeDriverDevice(input: {
  driverId: string;
  token: string;
}): Promise<void> {
  await db
    .delete(driverDevices)
    .where(and(eq(driverDevices.driverId, input.driverId), eq(driverDevices.token, input.token)));
}

/** Token perangkat milik sekumpulan driver — bahan pengiriman push. */
export async function listDriverDeviceTokens(
  driverIds: readonly string[],
): Promise<DriverDeviceRow[]> {
  if (driverIds.length === 0) return [];

  const rows = await db
    .select({
      driverId: driverDevices.driverId,
      token: driverDevices.token,
      platform: driverDevices.platform,
    })
    .from(driverDevices)
    .where(inArray(driverDevices.driverId, [...driverIds]));

  return rows.map((row) => ({
    driverId: row.driverId,
    token: row.token,
    platform: row.platform,
  }));
}

export interface CustomerDeviceRow {
  userId: string;
  token: string;
  platform: DevicePlatformValue;
}

/**
 * Mendaftarkan (atau menyegarkan) satu perangkat penumpang.
 *
 * Upsert pada token dengan alasan yang sama seperti driver: token Firebase milik satu
 * pemasangan aplikasi, dan pemasangan yang berganti pemilik harus berpindah baris — bukan
 * meninggalkan token yang menunjuk pengguna lama, yang akan mengirim kabar saldo ke orang
 * yang salah.
 */
export async function registerCustomerDevice(input: {
  userId: string;
  token: string;
  platform: DevicePlatformValue;
}): Promise<void> {
  const now = new Date();

  await db
    .insert(customerDevices)
    .values({
      userId: input.userId,
      token: input.token,
      platform: input.platform,
      lastSeenAt: now,
    })
    .onConflictDoUpdate({
      target: customerDevices.token,
      set: { userId: input.userId, platform: input.platform, lastSeenAt: now },
    });
}

/** Mencabut satu perangkat penumpang — dipanggil saat keluar; idempoten. */
export async function removeCustomerDevice(input: {
  userId: string;
  token: string;
}): Promise<void> {
  await db
    .delete(customerDevices)
    .where(
      and(eq(customerDevices.userId, input.userId), eq(customerDevices.token, input.token)),
    );
}

/** Token perangkat milik sekumpulan penumpang — bahan pengiriman push. */
export async function listCustomerDeviceTokens(
  userIds: readonly string[],
): Promise<CustomerDeviceRow[]> {
  if (userIds.length === 0) return [];

  const rows = await db
    .select({
      userId: customerDevices.userId,
      token: customerDevices.token,
      platform: customerDevices.platform,
    })
    .from(customerDevices)
    .where(inArray(customerDevices.userId, [...userIds]));

  return rows.map((row) => ({
    userId: row.userId,
    token: row.token,
    platform: row.platform,
  }));
}
