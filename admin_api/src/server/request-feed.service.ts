import { and, desc, eq, inArray, isNull } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, orders, users } from '@/db/schema';
import { distanceMeters } from '@/lib/geo';
import { logger } from '@/lib/logging';
import { publishDriverOffersEvent, publishStaffRequestsEvent } from '@/realtime/publish';
import {
  AVAILABLE_ORDER_STATUSES,
  OFFERABLE_SERVICE_TYPES,
  isAvailableOrder,
} from '@/types/orders';
import type { ChannelOrderOffer } from '@/types/realtime';
import type { SimulationRequestDTO, SimulationRequestRemovalReason } from '@/types/simulation';

import { notifyDriversOfferAvailable } from './push.service';
import { getOfferRadiusMeters } from './settings.service';

/**
 * Feed realtime untuk **daftar** order, bukan untuk satu perjalanan.
 *
 * Kenapa ada: dua daftar di sistem ini berubah karena perbuatan pihak lain — permintaan
 * penumpang yang masuk (dilihat staf di `/simulasi`) dan tawaran order di sekitar driver
 * (dilihat aplikasi driver). Sebelumnya keduanya hanya bisa diketahui dengan memanggil
 * endpoint daftar secara berkala. Modul ini yang mengubah "berkala" menjadi event: siapa pun
 * yang mengubah keadaan order memanggil fungsi `publish*` di sini, dan klien yang tersambung
 * ke kanal feed langsung tahu.
 *
 * Modul ini sengaja **tidak** mengimpor `order.service` (yang justru memanggilnya) supaya
 * tidak ada lingkaran impor; pembentukan payload dilakukan sendiri dengan query langsung.
 */

const AVAILABLE_STATUSES = [...AVAILABLE_ORDER_STATUSES];

/** Baris yang dibutuhkan kartu permintaan (daftar staf). */
function requestRowSelection() {
  return {
    id: orders.id,
    code: orders.code,
    status: orders.status,
    serviceType: orders.serviceType,
    paymentMethod: orders.paymentMethod,
    total: orders.total,
    distanceMeters: orders.distanceMeters,
    pickupAddress: orders.pickupAddress,
    pickupLat: orders.pickupLat,
    pickupLng: orders.pickupLng,
    dropAddress: orders.dropAddress,
    dropLat: orders.dropLat,
    dropLng: orders.dropLng,
    createdAt: orders.createdAt,
    customerId: users.id,
    customerName: users.name,
    customerPhone: users.phone,
  };
}

function requestQuery() {
  return db
    .select(requestRowSelection())
    .from(orders)
    .innerJoin(users, eq(users.id, orders.customerId));
}

type RequestRow = Awaited<ReturnType<typeof requestQuery>>[number];

function toRequestDTO(row: RequestRow, now: number): SimulationRequestDTO {
  return {
    id: row.id,
    code: row.code,
    status: row.status,
    service_type: row.serviceType,
    payment_method: row.paymentMethod,
    total: row.total,
    distance_meters: row.distanceMeters,
    customer: { id: row.customerId, name: row.customerName, phone: row.customerPhone },
    pickup: { address: row.pickupAddress, lat: row.pickupLat, lng: row.pickupLng },
    drop: { address: row.dropAddress, lat: row.dropLat, lng: row.dropLng },
    created_at: row.createdAt.toISOString(),
    waiting_seconds: Math.max(0, Math.round((now - row.createdAt.getTime()) / 1_000)),
  };
}

/**
 * Permintaan perjalanan yang datang **dari aplikasi penumpang** dan belum punya driver.
 *
 * Inilah sumber langkah 1 simulasi: staf tidak membuat permintaan sendiri, melainkan
 * mengambil salah satu permintaan nyata yang dikirim penumpang dari ponselnya. Endpoint ini
 * sekarang hanya dipanggil sebagai **snapshot** (saat halaman dibuka atau kanal tersambung
 * ulang); setelah itu kanal feed yang menjaga daftarnya tetap segar.
 */
export async function listSimulationRequests(limit = 20): Promise<SimulationRequestDTO[]> {
  const rows = await requestQuery()
    .where(and(isNull(orders.driverId), inArray(orders.status, AVAILABLE_STATUSES)))
    .orderBy(desc(orders.createdAt))
    .limit(Math.min(Math.max(limit, 1), 50));

  const now = Date.now();

  return rows.map((row) => toRequestDTO(row, now));
}

/** Satu permintaan saja — dipakai untuk mengisi payload event `request.available`. */
export async function simulationRequestById(orderId: string): Promise<SimulationRequestDTO | null> {
  const [row] = await requestQuery().where(eq(orders.id, orderId)).limit(1);
  return row ? toRequestDTO(row, Date.now()) : null;
}

/**
 * Permintaan baru muncul di daftar staf. Best-effort: kegagalan siaran tidak boleh
 * menggagalkan pembuatan order penumpang.
 */
export async function publishRequestAvailable(orderId: string): Promise<void> {
  try {
    const request = await simulationRequestById(orderId);
    // Order bisa sudah berubah sebelum sempat dibaca (mis. langsung diambil driver):
    // event untuk daftar yang sudah usang justru merusak UI, jadi lebih baik dilewati.
    if (!request || !AVAILABLE_STATUSES.includes(request.status)) return;

    await publishStaffRequestsEvent({
      type: 'request.available',
      request,
      at: new Date().toISOString(),
    });
  } catch (error) {
    logger.warn('request_feed_publish_failed', {
      order_id: orderId,
      event: 'request.available',
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Permintaan keluar dari daftar: sudah punya driver, atau dibatalkan.
 *
 * Hanya mengirim id-nya — klien yang memegang daftar tahu cara membuang satu baris, dan
 * tidak perlu tahu isi terbarunya untuk itu.
 */
export async function publishRequestRemoved(
  orderId: string,
  reason: SimulationRequestRemovalReason,
): Promise<void> {
  await publishStaffRequestsEvent({
    type: 'request.removed',
    request_id: orderId,
    reason,
    at: new Date().toISOString(),
  });
}

/** Driver online yang posisinya diketahui — kandidat penerima tawaran. */
async function driversWithPosition(): Promise<{ id: string; lat: number; lng: number }[]> {
  const rows = await db
    .select({ id: drivers.id, lat: drivers.lastLat, lng: drivers.lastLng })
    .from(drivers)
    .where(
      and(eq(drivers.isOnline, true), eq(drivers.status, 'active'), isNull(drivers.deletedAt)),
    );

  return rows
    .filter(
      (row): row is { id: string; lat: number; lng: number } =>
        row.lat !== null && row.lng !== null,
    )
    .map((row) => ({ id: row.id, lat: row.lat, lng: row.lng }));
}

function toOffer(
  row: { order: typeof orders.$inferSelect; customerName: string },
  distanceToPickup: number | null,
): ChannelOrderOffer {
  const order = row.order;

  return {
    order_id: order.id,
    code: order.code,
    service_type: order.serviceType,
    status: order.status,
    pickup: { address: order.pickupAddress, lat: order.pickupLat, lng: order.pickupLng },
    drop: { address: order.dropAddress, lat: order.dropLat, lng: order.dropLng },
    distance_meters: order.distanceMeters,
    total: order.total,
    payment_method: order.paymentMethod,
    customer_name: row.customerName,
    distance_to_pickup_meters: distanceToPickup,
    created_at: order.createdAt.toISOString(),
  };
}

async function loadOfferRow(orderId: string) {
  const [row] = await db
    .select({ order: orders, customerName: users.name })
    .from(orders)
    .innerJoin(users, eq(users.id, orders.customerId))
    .where(eq(orders.id, orderId))
    .limit(1);

  return row ?? null;
}

/**
 * Order baru ditawarkan ke setiap driver online yang berada dalam radius titik jemput.
 *
 * Pengirimannya **per driver** (kanal `driver:{id}:offers`), bukan satu kanal bersama, karena
 * jarak ke titik jemput berbeda-beda tiap driver dan order di luar radius tidak boleh
 * terlihat sama sekali.
 */
export async function publishOrderOfferAvailable(orderId: string): Promise<void> {
  try {
    const row = await loadOfferRow(orderId);
    if (!row) return;
    if (!isAvailableOrder(row.order.status, row.order.driverId)) return;
    if (!(OFFERABLE_SERVICE_TYPES as readonly string[]).includes(row.order.serviceType)) return;

    const candidates = await driversWithPosition();
    const pickup = { lat: row.order.pickupLat, lng: row.order.pickupLng };
    const at = new Date().toISOString();
    // Radius dibaca sekali per order (bukan per driver) dan memakai sumber yang sama dengan
    // penegakan di `driverAcceptOrder` — pengaturan dashboard, fallback konstanta.
    const radiusMeters = await getOfferRadiusMeters();

    // Jarak dihitung sekali per kandidat, lalu daftar penerima yang sama dipakai untuk kanal
    // **dan** notifikasi push — supaya tidak ada dua perhitungan radius yang bisa berbeda.
    const recipients = candidates
      .map((driver) => ({
        driver,
        distance: distanceMeters({ lat: driver.lat, lng: driver.lng }, pickup),
      }))
      .filter((entry) => entry.distance <= radiusMeters);

    await Promise.all(
      recipients.map((entry) =>
        publishDriverOffersEvent(entry.driver.id, {
          type: 'order.available',
          offer: toOffer(row, entry.distance),
          at,
        }),
      ),
    );

    // Notifikasi push menempel di titik yang sudah menentukan penerima tawaran. Best-effort:
    // `notifyDriversOfferAvailable` gagal-diam (mis. tanpa kredensial FCM), dan kegagalannya
    // tidak boleh menggagalkan order — kanal tetap jalur utamanya.
    await notifyDriversOfferAvailable({
      driverIds: recipients.map((entry) => entry.driver.id),
      orderId: row.order.id,
      code: row.order.code,
      pickupAddress: row.order.pickupAddress,
      total: row.order.total,
    });
  } catch (error) {
    logger.warn('driver_feed_publish_failed', {
      order_id: orderId,
      event: 'order.available',
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Order sudah tidak bisa diambil lagi.
 *
 * Dikirim ke driver online di sekitar titik jemput order tersebut — daftar penerima
 * dihitung ulang, bukan disimpan, karena posisi driver berubah-ubah dan menyimpan daftar
 * per order berarti menambah tabel untuk sesuatu yang bisa gagal secara jinak: driver yang
 * tidak menerima event ini tetap sinkron saat menyambung ulang (snapshot), sedangkan
 * mengirim ke seluruh driver online hanya membuang percakapan.
 */
export async function publishOrderOfferRemoved(orderId: string): Promise<void> {
  try {
    const row = await loadOfferRow(orderId);
    if (!row) return;

    const candidates = await driversWithPosition();
    const pickup = { lat: row.order.pickupLat, lng: row.order.pickupLng };
    const at = new Date().toISOString();
    // Penerima `order.removed` harus dihitung dengan radius yang sama seperti saat ditawarkan,
    // supaya driver yang tadinya menerima tawaran pasti menerima pencabutannya.
    const radiusMeters = await getOfferRadiusMeters();

    await Promise.all(
      candidates.map((driver) => {
        const distance = distanceMeters({ lat: driver.lat, lng: driver.lng }, pickup);
        if (distance > radiusMeters) return Promise.resolve();

        return publishDriverOffersEvent(driver.id, {
          type: 'order.removed',
          order_id: orderId,
          at,
        });
      }),
    );
  } catch (error) {
    logger.warn('driver_feed_publish_failed', {
      order_id: orderId,
      event: 'order.removed',
      error: error instanceof Error ? error.message : String(error),
    });
  }
}
