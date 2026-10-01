import { and, eq, inArray } from 'drizzle-orm';

import { db } from '@/db/client';
import { driverDevices } from '@/db/schema';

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
