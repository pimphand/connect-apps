import { distanceMeters, type LatLng } from '@/lib/geo';
import { DRIVER_OFFER_RADIUS_METERS } from '@/types/orders';

/**
 * Posisi driver dianggap basi setelah 5 menit tanpa pembaruan. Basi **tidak** dipakai untuk
 * menyaring tawaran: driver yang aplikasinya lama tidak mengirim posisi bisa saja sudah puluhan
 * kilometer dari titik terakhirnya, jadi titik itu tidak boleh dipercaya.
 */
export const DRIVER_POSITION_MAX_AGE_MS = 5 * 60 * 1000;

export interface DriverPositionSnapshot {
  lat: number | null;
  lng: number | null;
  lastSeenAt: Date | null;
}

export type OfferRadiusReason = 'position_unknown' | 'position_stale' | 'out_of_range';

export type OfferRadiusCheck =
  | { ok: true; distanceMeters: number }
  | { ok: false; reason: OfferRadiusReason; distanceMeters: number | null };

/**
 * Satu-satunya tempat keputusan "boleh menerima order ini?" dihitung. Dipakai jalur penerimaan
 * (`driverAcceptOrder`) dan menjadi acuan jalur penawaran (`listAvailableOrdersForDriver`)
 * supaya aturannya tidak pernah berbeda antara "siapa yang melihat" dan "apa yang boleh diambil".
 *
 * Sengaja murni (tanpa db/HTTP) agar bisa diuji tanpa basis data: pemanggil yang menerjemahkan
 * hasilnya menjadi `AppError`.
 */
export function checkOfferRadius(input: {
  position: DriverPositionSnapshot;
  pickup: LatLng;
  now: Date;
  radiusMeters?: number;
  maxAgeMs?: number;
}): OfferRadiusCheck {
  const { lat, lng, lastSeenAt } = input.position;

  // Posisi yang belum diketahui tidak dihitung jaraknya sama sekali.
  if (typeof lat !== 'number' || typeof lng !== 'number') {
    return { ok: false, reason: 'position_unknown', distanceMeters: null };
  }

  const distance = distanceMeters({ lat, lng }, input.pickup);

  // Basi diperiksa lebih dulu daripada jarak: pesannya berbeda, dan angka jaraknya tetap dibawa
  // supaya operator bisa melihat seberapa jauh titik lama itu.
  if (lastSeenAt === null || input.now.getTime() - lastSeenAt.getTime() > (input.maxAgeMs ?? DRIVER_POSITION_MAX_AGE_MS)) {
    return { ok: false, reason: 'position_stale', distanceMeters: distance };
  }

  if (!isWithinOfferRadius(distance, input.radiusMeters)) {
    return { ok: false, reason: 'out_of_range', distanceMeters: distance };
  }

  return { ok: true, distanceMeters: distance };
}

/**
 * Entri **tanpa** posisi (`null`) sengaja dianggap di luar radius. Sebelumnya `null` lolos
 * sebagai "tidak diketahui jaraknya", sehingga driver yang lokasinya belum terkirim justru
 * melihat seluruh kandidat.
 */
export function isWithinOfferRadius(distance: number | null, radiusMeters?: number): boolean {
  if (distance === null) return false;

  return distance <= (radiusMeters ?? DRIVER_OFFER_RADIUS_METERS);
}

/**
 * Posisi yang dipakai untuk menyusun daftar tawaran: kiriman klien bila ada, selain itu
 * posisi yang sudah tersimpan di server.
 *
 * Aplikasi driver tidak mengirim koordinat saat meminta snapshot — server sudah punya posisi
 * dari laporan `/driver/location` dan `/driver/availability`. Tanpa cadangan ini daftarnya
 * selalu kosong (entri tanpa jarak dianggap di luar radius), dan itulah yang membuat driver
 * terdekat tidak pernah melihat order. Posisi tersimpan juga yang dipakai saat ACC
 * (`driverAcceptOrder`), jadi yang dilihat dan yang boleh diambil memakai acuan yang sama.
 */
export function resolveOfferPosition(
  requested: { lat?: number | undefined; lng?: number | undefined },
  stored: { lat: number | null; lng: number | null },
): { lat: number | undefined; lng: number | undefined } {
  return {
    lat: requested.lat ?? stored.lat ?? undefined,
    lng: requested.lng ?? stored.lng ?? undefined,
  };
}
