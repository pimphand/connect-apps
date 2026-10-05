import { and, desc, eq, inArray, isNull } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, orderOffers, orders, users } from '@/db/schema';
import { distanceMeters } from '@/lib/geo';
import { logger } from '@/lib/logging';
import {
  publishDriverOffersEvent,
  publishStaffRequestsEvent,
  scheduleOrderOfferDeadline,
} from '@/realtime/publish';
import {
  AVAILABLE_ORDER_STATUSES,
  isAvailableOrder,
  isOfferableServiceType,
  vehicleTypeForService,
} from '@/types/orders';
import type { ChannelOrderOffer } from '@/types/realtime';
import type { SimulationRequestDTO, SimulationRequestRemovalReason } from '@/types/simulation';

import { recordOfferWave, selectOfferRecipients, type ExpiredOffer } from './offer.service';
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

/**
 * Driver online yang posisinya diketahui — kandidat penerima tawaran.
 *
 * `vehicleType` (opsional) menyaring ke kendaraan tertentu supaya siaran radius tidak pernah
 * mengirim order mobil ke driver motor. Pemanggil yang hanya ingin **mencabut** tawaran
 * (order.removed) memanggilnya tanpa filter: lebih aman memberi tahu semua orang yang mungkin
 * memegang kartunya daripada ada satu yang tertinggal.
 */
async function driversWithPosition(
  vehicleType?: string,
): Promise<{ id: string; lat: number; lng: number }[]> {
  const rows = await db
    .select({ id: drivers.id, lat: drivers.lastLat, lng: drivers.lastLng })
    .from(drivers)
    .where(
      and(
        eq(drivers.isOnline, true),
        eq(drivers.status, 'active'),
        vehicleType ? eq(drivers.vehicleType, vehicleType) : undefined,
        isNull(drivers.deletedAt),
      ),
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
  expiresAt: Date | null = null,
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
    expires_at: expiresAt?.toISOString() ?? null,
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
 * Menawarkan **satu gelombang** order ke driver teratas menurut peringkat
 * `jarak → rating → skor` (docs/phase3_rating.md §15). Gelombang dicatat di `order_offers`,
 * jadi driver yang sama tidak ditawari dua kali untuk order yang sama.
 *
 * Pengirimannya **per driver** (kanal `driver:{id}:offers`), bukan satu kanal bersama, karena
 * jarak ke titik jemput berbeda-beda tiap driver.
 */
export async function startOrderOfferWave(
  orderId: string,
  wave: number,
): Promise<{ offered: number; expiresAt: Date | null }> {
  const row = await loadOfferRow(orderId);
  if (!row) return { offered: 0, expiresAt: null };
  if (!isAvailableOrder(row.order.status, row.order.driverId)) {
    return { offered: 0, expiresAt: null };
  }
  if (!isOfferableServiceType(row.order.serviceType)) {
    return { offered: 0, expiresAt: null };
  }

  const recipients = await selectOfferRecipients(orderId);
  if (recipients.length === 0) return { offered: 0, expiresAt: null };

  const { expiresAt } = await recordOfferWave({ orderId, wave, recipients });

  const at = new Date().toISOString();
  await Promise.all(
    recipients.map((entry) =>
      publishDriverOffersEvent(entry.driverId, {
        type: 'order.available',
        offer: toOffer(row, entry.distanceMeters, expiresAt),
        at,
      }),
    ),
  );

  // Notifikasi push menempel di titik yang sudah menentukan penerima tawaran. Best-effort:
  // `notifyDriversOfferAvailable` gagal-diam (mis. tanpa kredensial FCM), dan kegagalannya
  // tidak boleh menggagalkan order — kanal tetap jalur utamanya.
  await notifyDriversOfferAvailable({
    driverIds: recipients.map((entry) => entry.driverId),
    orderId: row.order.id,
    code: row.order.code,
    pickupAddress: row.order.pickupAddress,
    total: row.order.total,
  });

  return { offered: recipients.length, expiresAt };
}

/**
 * Fallback: siarkan order ke **semua** driver online di dalam radius. Dipakai hanya bila
 * tawaran terarah tidak menemukan kandidat (mis. semua kandidat sudah pernah ditawari).
 */
export async function broadcastOrderOfferAvailable(orderId: string): Promise<void> {
  const row = await loadOfferRow(orderId);
  if (!row) return;
  if (!isAvailableOrder(row.order.status, row.order.driverId)) return;

  // Order yang layanannya tidak dikenal tidak disiarkan ke siapa pun; kalau dikenal, siaran
  // dibatasi ke kendaraan yang cocok dengan order itu.
  const requiredVehicle = vehicleTypeForService(row.order.serviceType);
  if (!requiredVehicle) return;

  const candidates = await driversWithPosition(requiredVehicle);
  const pickup = { lat: row.order.pickupLat, lng: row.order.pickupLng };
  const at = new Date().toISOString();
  // Radius dibaca sekali per order (bukan per driver) dan memakai sumber yang sama dengan
  // penegakan di `driverAcceptOrder` — pengaturan dashboard, fallback konstanta.
  const radiusMeters = await getOfferRadiusMeters();

  // Driver yang sudah pernah ditawari order ini (diam atau menolak) **tidak** ditawari lagi —
  // aturan yang sama dengan gelombang terarah. Tanpa ini, fallback siaran justru mengembalikan
  // tawaran ke driver yang jelas-jelas tidak mengambilnya, dan "jangan tawarkan lagi" gagal
  // justru di jalur cadangan.
  const alreadyOffered = new Set(
    (
      await db
        .select({ driverId: orderOffers.driverId })
        .from(orderOffers)
        .where(eq(orderOffers.orderId, orderId))
    ).map((row) => row.driverId),
  );

  // Jarak dihitung sekali per kandidat, lalu daftar penerima yang sama dipakai untuk kanal
  // **dan** notifikasi push — supaya tidak ada dua perhitungan radius yang bisa berbeda.
  const recipients = candidates
    .map((driver) => ({
      driver,
      distance: distanceMeters({ lat: driver.lat, lng: driver.lng }, pickup),
    }))
    .filter((entry) => entry.distance <= radiusMeters && !alreadyOffered.has(entry.driver.id));

  await Promise.all(
    recipients.map((entry) =>
      publishDriverOffersEvent(entry.driver.id, {
        type: 'order.available',
        // Siaran radius tidak punya baris tawaran ber-jendela per driver: tanpa batas waktu.
        offer: toOffer(row, entry.distance, null),
        at,
      }),
    ),
  );

  await notifyDriversOfferAvailable({
    driverIds: recipients.map((entry) => entry.driver.id),
    orderId: row.order.id,
    code: row.order.code,
    pickupAddress: row.order.pickupAddress,
    total: row.order.total,
  });
}

/**
 * Titik masuk saat order baru dibuat: gelombang pertama; bila tidak ada kandidat terarah,
 * jatuh ke siaran radius supaya order tidak "yatim" hanya karena semua driver sudah pernah
 * ditawari.
 */
export async function publishOrderOfferAvailable(orderId: string): Promise<void> {
  let waveFailed = false;

  try {
    const result = await startOrderOfferWave(orderId, 1);
    if (result.offered > 0) {
      // Alarm per order: tepat saat jendela 15 detik habis, gelombang berikutnya ditawarkan
      // tanpa menunggu cron (yang minimumnya satu menit di Cloudflare).
      if (result.expiresAt) await scheduleOrderOfferDeadline(orderId, result.expiresAt.getTime());
      return;
    }
  } catch (error) {
    // Tawaran terarah gagal (mis. tabel `order_offers` belum termigrasi): jangan biarkan order
    // tanpa tawaran sama sekali — jatuh ke siaran radius, perilaku sebelum fase 3.1.
    waveFailed = true;
    logger.warn('driver_feed_wave_failed', {
      order_id: orderId,
      event: 'order.available',
      error: error instanceof Error ? error.message : String(error),
    });
  }

  try {
    await broadcastOrderOfferAvailable(orderId);
  } catch (error) {
    logger.warn('driver_feed_publish_failed', {
      order_id: orderId,
      event: 'order.available',
      fallback: waveFailed,
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Memberi tahu **satu** driver bahwa satu order tidak lagi bisa diambilnya (menolak, atau
 * tawarannya dialihkan). Dipakai oleh alur "Tolak" di aplikasi driver supaya kartunya langsung
 * hilang tanpa menunggu event radius berikutnya.
 */
export async function publishOrderOfferRemovedForDriver(
  orderId: string,
  driverId: string,
): Promise<void> {
  try {
    await publishDriverOffersEvent(driverId, {
      type: 'order.removed',
      order_id: orderId,
      at: new Date().toISOString(),
    });
  } catch (error) {
    logger.warn('driver_feed_publish_failed', {
      order_id: orderId,
      driver_id: driverId,
      event: 'order.removed',
      error: error instanceof Error ? error.message : String(error),
    });
  }
}

/**
 * Memberi tahu driver yang tawarannya melewati jendela supaya kartunya hilang dari aplikasi.
 *
 * Tanpa ini, driver yang tidak merespons tetap melihat tawaran yang sudah dialihkan ke driver
 * lain dan menekan tombol yang tidak akan pernah berhasil. Best-effort: kegagalan kanal tidak
 * boleh menghentikan pengalihan order itu sendiri.
 */
export async function notifyExpiredOffers(offers: readonly ExpiredOffer[]): Promise<void> {
  if (offers.length === 0) return;

  const at = new Date().toISOString();

  await Promise.all(
    offers.map((offer) =>
      publishDriverOffersEvent(offer.driverId, {
        type: 'order.removed',
        order_id: offer.orderId,
        at,
      }),
    ),
  );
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
