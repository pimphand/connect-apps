import { randomUUID } from 'node:crypto';

import { and, desc, eq, inArray, sql, type SQL } from 'drizzle-orm';

import { db } from '@/db/client';
import { driverDocuments, drivers, orderEvents, orders } from '@/db/schema';
import { businessError, conflict, notFound } from '@/lib/http/errors';
import { buildPage, clampLimit, decodeCursor } from '@/lib/pagination';
import { publishOrderEvent } from '@/realtime/publish';
import type { DriverDocumentKind } from '@/types/drivers';
import { DRIVER_TRACKED_STATUSES } from '@/types/orders';

import { recordAudit } from './audit.service';
import {
  discardDriverAsset,
  imageMimeForKey,
  isStoredObjectKey,
  storeDriverDocument,
  storeDriverPhoto,
} from './driver-asset.service';
import { toDriverDTO, toDriverDocumentDTO, type DriverDetailDTO, type DriverDTO, type DriverRow } from './dto';
import { cursorCondition } from './paging';
import { buildDriverLocationEvent } from './route.service';

const REQUIRED_DOCUMENTS: readonly ('ktp' | 'sim' | 'stnk')[] = ['ktp', 'sim', 'stnk'];

export interface DriverFilters {
  cursor?: string | undefined;
  limit?: string | number | undefined;
  status?: DriverRow['status'] | undefined;
  online?: boolean | undefined;
  search?: string | undefined;
}

export async function listDrivers(
  filters: DriverFilters,
): Promise<{ items: DriverDTO[]; hasMore: boolean; nextCursor: string | null }> {
  const limit = clampLimit(filters.limit);
  const cursor = filters.cursor ? decodeCursor(filters.cursor) : null;

  const conditions: SQL[] = [sql`${drivers.deletedAt} IS NULL`];
  const cursorWhere = cursorCondition(drivers.createdAt, drivers.id, cursor);
  if (cursorWhere) conditions.push(cursorWhere);
  if (filters.status) conditions.push(eq(drivers.status, filters.status));
  if (filters.online !== undefined) conditions.push(eq(drivers.isOnline, filters.online));
  if (filters.search) {
    const term = `%${filters.search}%`;
    conditions.push(sql`(${drivers.name} ILIKE ${term} OR ${drivers.phone} ILIKE ${term} OR ${drivers.plateNumber} ILIKE ${term})`);
  }

  const rows = await db
    .select()
    .from(drivers)
    .where(and(...conditions))
    .orderBy(desc(drivers.createdAt), desc(drivers.id))
    .limit(limit + 1);

  const page = buildPage(
    rows.map((row) => ({ id: row.id, createdAt: row.createdAt, row })),
    limit,
  );

  return {
    items: page.items.map((entry) => toDriverDTO(entry.row)),
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  };
}

export async function getDriverById(driverId: string): Promise<DriverRow> {
  const [row] = await db.select().from(drivers).where(eq(drivers.id, driverId)).limit(1);
  if (!row || row.deletedAt) throw notFound('Driver tidak ditemukan.');

  return row;
}

/**
 * Profil lengkap driver. `options.asStaff` mengubah alamat berkas dokumen yang dikirim: staf
 * diarahkan ke jalur staf, pemiliknya ke jalur pemilik (lihat `toDriverDocumentDTO`).
 */
export async function getDriverDetail(
  driverId: string,
  options: { asStaff?: boolean } = {},
): Promise<DriverDetailDTO> {
  const driver = await getDriverById(driverId);

  const [documents, stats] = await Promise.all([
    db.select().from(driverDocuments).where(eq(driverDocuments.driverId, driverId)).orderBy(driverDocuments.kind),
    db
      .select({
        completed: sql<number>`COUNT(*) FILTER (WHERE ${orders.status} = 'completed')::int`,
        cancelled: sql<number>`COUNT(*) FILTER (WHERE ${orders.status} = 'cancelled')::int`,
      })
      .from(orders)
      .where(eq(orders.driverId, driverId)),
  ]);

  const counts = stats[0];

  return {
    ...toDriverDTO(driver),
    location:
      driver.lastLat !== null && driver.lastLng !== null
        ? { lat: driver.lastLat, lng: driver.lastLng }
        : null,
    documents: documents.map((document) => toDriverDocumentDTO(document, options)),
    completed_orders: counts?.completed ?? 0,
    cancelled_orders: counts?.cancelled ?? 0,
  };
}

/**
 * Mengganti foto profil driver.
 *
 * Urutannya sengaja: unggah dulu, baru barisnya menunjuk kunci baru, baru objek lama dibuang.
 * Kalau urutannya dibalik — hapus dulu, unggah kemudian — dan unggahannya gagal, driver
 * kehilangan fotonya tanpa mendapat gantinya. Objek lama yang tertinggal sesaat jauh lebih
 * ringan daripada foto yang hilang.
 */
export async function updateDriverPhoto(input: {
  driverId: string;
  bytes: Uint8Array;
}): Promise<DriverDTO> {
  const driver = await getDriverById(input.driverId);
  const stored = await storeDriverPhoto({ driverId: driver.id, bytes: input.bytes });

  const [updated] = await db
    .update(drivers)
    .set({ photoKey: stored.key, updatedAt: new Date() })
    .where(eq(drivers.id, driver.id))
    .returning();

  if (!updated) {
    await discardDriverAsset(stored.key);
    throw notFound('Driver tidak ditemukan.');
  }

  await discardDriverAsset(driver.photoKey);

  return toDriverDTO(updated);
}

/** Menghapus foto profil; aplikasi kembali memakai avatar bawaan. */
export async function removeDriverPhoto(driverId: string): Promise<DriverDTO> {
  const driver = await getDriverById(driverId);
  const previous = driver.photoKey;

  const [updated] = await db
    .update(drivers)
    .set({ photoKey: null, updatedAt: new Date() })
    .where(eq(drivers.id, driver.id))
    .returning();

  if (!updated) throw notFound('Driver tidak ditemukan.');
  await discardDriverAsset(previous);

  return toDriverDTO(updated);
}

/** Foto profil driver sebagai objek bucket, atau `null` kalau belum pernah diunggah. */
export async function getDriverPhotoAsset(
  driverId: string,
): Promise<{ key: string; mime: string } | null> {
  const driver = await getDriverById(driverId);
  if (!driver.photoKey) return null;

  return { key: driver.photoKey, mime: imageMimeForKey(driver.photoKey) };
}

/**
 * Menyimpan dokumen hasil unggahan driver (mengganti yang lama untuk jenis yang sama).
 *
 * Unggahan baru **mereset verifikasi**: dokumen yang berubah isinya tidak boleh tetap
 * dianggap sudah diperiksa admin. Status akun tidak ikut turun — driver yang sudah aktif
 * tidak boleh mendadak tidak bisa Online hanya karena memperbarui foto STNK-nya — tetapi
 * dokumennya kembali menunggu tinjauan.
 */
export async function storeDriverDocumentUpload(input: {
  driverId: string;
  kind: DriverDocumentKind;
  bytes: Uint8Array;
}): Promise<DriverDetailDTO> {
  const driver = await getDriverById(input.driverId);
  const stored = await storeDriverDocument({
    driverId: driver.id,
    kind: input.kind,
    bytes: input.bytes,
  });

  const [existing] = await db
    .select()
    .from(driverDocuments)
    .where(and(eq(driverDocuments.driverId, driver.id), eq(driverDocuments.kind, input.kind)))
    .limit(1);

  const now = new Date();

  try {
    if (existing) {
      await db
        .update(driverDocuments)
        .set({
          fileUrl: stored.key,
          verifiedAt: null,
          verifiedBy: null,
          rejectionReason: null,
          updatedAt: now,
        })
        .where(eq(driverDocuments.id, existing.id));
    } else {
      await db.insert(driverDocuments).values({
        id: randomUUID(),
        driverId: driver.id,
        kind: input.kind,
        fileUrl: stored.key,
      });
    }
  } catch (error) {
    // Barisnya gagal tersimpan, jadi berkasnya tidak dirujuk siapa pun — buang, jangan menumpuk.
    await discardDriverAsset(stored.key);
    throw error;
  }

  // Objek lama dibuang hanya setelah barisnya menunjuk yang baru, dan hanya kalau ia memang
  // objek kita: baris lama yang diisi staf berisi URL penuh dan bukan milik bucket ini.
  if (existing && isStoredObjectKey(existing.fileUrl)) {
    await discardDriverAsset(existing.fileUrl);
  }

  return getDriverDetail(driver.id);
}

/**
 * Berkas dokumen sebagai objek bucket **hanya kalau** barisnya berisi kunci objek. Baris lama
 * berupa URL penuh tidak lewat sini — pemanggil memakai URL-nya langsung.
 */
export async function getDriverDocumentAsset(input: {
  driverId: string;
  kind: DriverDocumentKind;
}): Promise<{ key: string; mime: string } | null> {
  const [document] = await db
    .select()
    .from(driverDocuments)
    .where(and(eq(driverDocuments.driverId, input.driverId), eq(driverDocuments.kind, input.kind)))
    .limit(1);

  if (!document || !isStoredObjectKey(document.fileUrl)) return null;

  return { key: document.fileUrl, mime: imageMimeForKey(document.fileUrl) };
}

export async function verifyDriverDocument(input: {
  staff: { id: string };
  driverId: string;
  kind: 'ktp' | 'sim' | 'stnk';
  approved: boolean;
  rejectionReason?: string | undefined;
  ip: string | null;
}): Promise<DriverDetailDTO> {
  const driver = await getDriverById(input.driverId);

  const [document] = await db
    .select()
    .from(driverDocuments)
    .where(and(eq(driverDocuments.driverId, driver.id), eq(driverDocuments.kind, input.kind)))
    .limit(1);

  if (!document) throw notFound('Dokumen driver ini belum diunggah.');
  if (document.verifiedAt) throw conflict('DOCUMENT_ALREADY_VERIFIED', 'Dokumen ini sudah diverifikasi.');
  if (!input.approved && !input.rejectionReason) {
    throw businessError('REJECTION_REASON_REQUIRED', 'Alasan penolakan wajib diisi.');
  }

  const now = new Date();
  await db
    .update(driverDocuments)
    .set({
      verifiedAt: input.approved ? now : null,
      verifiedBy: input.staff.id,
      rejectionReason: input.approved ? null : (input.rejectionReason ?? null),
      updatedAt: now,
    })
    .where(eq(driverDocuments.id, document.id));

  if (input.approved) {
    // Driver hanya aktif setelah semua dokumen wajib terverifikasi.
    const verifiedRows = await db
      .select({ kind: driverDocuments.kind })
      .from(driverDocuments)
      .where(and(eq(driverDocuments.driverId, driver.id), sql`${driverDocuments.verifiedAt} IS NOT NULL`));

    const verifiedKinds = new Set(verifiedRows.map((row) => row.kind));
    const allVerified = REQUIRED_DOCUMENTS.every((kind) => verifiedKinds.has(kind));

    if (allVerified && driver.status === 'pending') {
      await db
        .update(drivers)
        .set({ status: 'active', updatedAt: now })
        .where(eq(drivers.id, driver.id));
    }
  }

  await recordAudit({
    staffUserId: input.staff.id,
    action: input.approved ? 'driver.verify_document' : 'driver.reject_document',
    entityType: 'driver',
    entityId: driver.id,
    before: { kind: input.kind, verified_at: document.verifiedAt },
    after: {
      kind: input.kind,
      verified_at: input.approved ? now.toISOString() : null,
      rejection_reason: input.approved ? null : (input.rejectionReason ?? null),
    },
    ip: input.ip,
  });

  return getDriverDetail(driver.id, { asStaff: true });
}

export async function setDriverStatus(input: {
  staff: { id: string };
  driverId: string;
  action: 'suspend' | 'activate';
  reason?: string | undefined;
  ip: string | null;
}): Promise<DriverDetailDTO> {
  const driver = await getDriverById(input.driverId);

  if (input.action === 'suspend' && !input.reason) {
    throw businessError('REASON_REQUIRED', 'Alasan suspend wajib diisi.');
  }
  if (input.action === 'suspend' && driver.status === 'suspended') {
    throw conflict('DRIVER_ALREADY_SUSPENDED', 'Driver ini sudah disuspend.');
  }

  const nextStatus = input.action === 'suspend' ? 'suspended' : 'active';
  const now = new Date();

  await db
    .update(drivers)
    .set({ status: nextStatus, isOnline: false, updatedAt: now })
    .where(eq(drivers.id, driver.id));

  await recordAudit({
    staffUserId: input.staff.id,
    action: input.action === 'suspend' ? 'driver.suspend' : 'driver.activate',
    entityType: 'driver',
    entityId: driver.id,
    before: { status: driver.status },
    after: { status: nextStatus, reason: input.reason ?? null },
    ip: input.ip,
  });

  return getDriverDetail(driver.id, { asStaff: true });
}

export async function setDriverAvailability(input: {
  driverId: string;
  isOnline: boolean;
  lat?: number | undefined;
  lng?: number | undefined;
}): Promise<DriverDTO> {
  const driver = await getDriverById(input.driverId);

  if (driver.status !== 'active') {
    throw conflict('DRIVER_NOT_ACTIVE', 'Driver belum aktif, tidak bisa mengubah status online.');
  }

  const now = new Date();
  const [updated] = await db
    .update(drivers)
    .set({
      isOnline: input.isOnline,
      lastSeenAt: now,
      updatedAt: now,
      ...(input.lat !== undefined && input.lng !== undefined
        ? { lastLat: input.lat, lastLng: input.lng }
        : {}),
    })
    .where(eq(drivers.id, driver.id))
    .returning();

  if (!updated) throw notFound('Driver tidak ditemukan.');

  return toDriverDTO(updated);
}

/**
 * Menyimpan posisi terakhir driver dan mengembalikan id order yang sedang ia jalani.
 * Endpoint lokasi memakai daftar itu untuk menyiarkan event realtime — jadi bagian
 * "ke order mana event ini dikirim" ditentukan query yang sama dengan penyimpanan.
 */
export async function updateDriverLocation(input: {
  driverId: string;
  lat: number;
  lng: number;
}): Promise<string[]> {
  const now = new Date();

  await db
    .update(drivers)
    .set({ lastLat: input.lat, lastLng: input.lng, lastSeenAt: now, updatedAt: now })
    .where(eq(drivers.id, input.driverId));

  const rows = await db
    .select({ id: orders.id })
    .from(orders)
    .where(and(eq(orders.driverId, input.driverId), inArray(orders.status, [...DRIVER_TRACKED_STATUSES])))
    .limit(5);

  return rows.map((row) => row.id);
}

/**
 * Menyimpan posisi driver **dan** menyiarkannya ke kanal realtime order yang sedang
 * ia jalani (best-effort: kegagalan siaran tidak membatalkan posisi yang sudah
 * tersimpan). Dipakai endpoint lokasi aplikasi driver dan mesin simulasi dashboard
 * supaya keduanya menghasilkan event yang identik — peta penumpang tidak bisa
 * membedakan mana yang menggerakkan driver.
 */
export async function recordDriverLocation(input: {
  driverId: string;
  lat: number;
  lng: number;
}): Promise<string[]> {
  const orderIds = await updateDriverLocation(input);
  if (orderIds.length === 0) return orderIds;

  const at = new Date().toISOString();

  for (const orderId of orderIds) {
    const event = await buildDriverLocationEvent({
      orderId,
      driverPosition: { lat: input.lat, lng: input.lng },
      at,
    });

    if (event) await publishOrderEvent(event);
  }

  return orderIds;
}

/** Posisi driver untuk order aktif; null kalau driver belum pernah mengirim lokasi. */
export async function getOrderDriverLocation(
  orderId: string,
): Promise<{ lat: number; lng: number; updated_at: string } | null> {
  const [row] = await db
    .select({
      lat: drivers.lastLat,
      lng: drivers.lastLng,
      lastSeenAt: drivers.lastSeenAt,
    })
    .from(orders)
    .innerJoin(drivers, eq(drivers.id, orders.driverId))
    .where(eq(orders.id, orderId))
    .limit(1);

  if (!row || row.lat === null || row.lng === null) return null;

  return {
    lat: row.lat,
    lng: row.lng,
    updated_at: (row.lastSeenAt ?? new Date()).toISOString(),
  };
}

/** Waktu tunggu sampai driver pertama ditugaskan, rata-rata hari ini (detik). */
export async function averageAssignmentWaitSeconds(since: Date): Promise<number | null> {
  const rows = await db
    .select({
      orderId: orders.id,
      createdAt: orders.createdAt,
      assignedAt: sql<string>`MIN(${orderEvents.createdAt})`,
    })
    .from(orders)
    .innerJoin(
      orderEvents,
      and(eq(orderEvents.orderId, orders.id), eq(orderEvents.toStatus, 'driver_assigned')),
    )
    .where(sql`${orders.createdAt} >= ${since}`)
    .groupBy(orders.id, orders.createdAt);

  if (rows.length === 0) return null;

  const totalSeconds = rows.reduce((sum, row) => {
    const assignedAt = new Date(row.assignedAt);
    return sum + Math.max((assignedAt.getTime() - row.createdAt.getTime()) / 1000, 0);
  }, 0);

  return Math.round(totalSeconds / rows.length);
}

export async function countDriversByState(): Promise<{
  online: number;
  pending_review: number;
  suspended: number;
}> {
  const rows = await db
    .select({
      online: sql<number>`COUNT(*) FILTER (WHERE ${drivers.isOnline} = true AND ${drivers.status} = 'active')::int`,
      pendingReview: sql<number>`COUNT(*) FILTER (WHERE ${drivers.status} = 'pending')::int`,
      suspended: sql<number>`COUNT(*) FILTER (WHERE ${drivers.status} = 'suspended')::int`,
    })
    .from(drivers)
    .where(sql`${drivers.deletedAt} IS NULL`);

  const row = rows[0];

  return {
    online: row?.online ?? 0,
    pending_review: row?.pendingReview ?? 0,
    suspended: row?.suspended ?? 0,
  };
}
