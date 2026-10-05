export const ORDER_STATUSES = [
  'pending',
  'searching_driver',
  'driver_assigned',
  'driver_arriving',
  'driver_arrived',
  'trip_started',
  'completed',
  'cancelled',
] as const;

export type OrderStatus = (typeof ORDER_STATUSES)[number];

export const ACTOR_TYPES = ['customer', 'driver', 'ops', 'admin', 'system'] as const;
export type ActorType = (typeof ACTOR_TYPES)[number];

/**
 * Satu-satunya daftar transisi yang sah. Dipakai fare/order service, validasi API,
 * dan tampilan tombol di dashboard — tidak boleh ada daftar kedua di tempat lain.
 */
const TRANSITIONS: Record<OrderStatus, readonly OrderStatus[]> = {
  pending: ['searching_driver', 'cancelled'],
  searching_driver: ['driver_assigned', 'cancelled'],
  driver_assigned: ['driver_arriving', 'cancelled'],
  driver_arriving: ['driver_arrived', 'cancelled'],
  driver_arrived: ['trip_started', 'cancelled'],
  // Perjalanan yang sudah jalan tetap bisa dihentikan, tapi **hanya oleh staf**
  // (lihat STAFF_CANCELLABLE_STATUSES) — penumpang tidak boleh membatalkan
  // perjalanan yang sedang berlangsung dari aplikasi.
  trip_started: ['completed', 'cancelled'],
  completed: [],
  cancelled: [],
};

/**
 * Status yang boleh dibatalkan **penumpang sendiri** dari aplikasi.
 *
 * Dipetakan apa adanya ke `can_cancel` di DTO, jadi `trip_started` sengaja tidak
 * ikut walau transisinya sah: pembatalan di tengah perjalanan adalah keputusan
 * operasional yang hanya boleh diambil staf.
 */
export const CANCELLABLE_STATUSES: readonly OrderStatus[] = [
  'pending',
  'searching_driver',
  'driver_assigned',
  'driver_arriving',
  'driver_arrived',
];

/**
 * Status yang boleh dibatalkan staf dari dashboard: semua tahap sebelum order
 * selesai, termasuk perjalanan yang sedang berjalan (`trip_started`).
 * Dipetakan ke `can_cancel_staff` di DTO — jangan dipakai untuk klien penumpang.
 */
export const STAFF_CANCELLABLE_STATUSES: readonly OrderStatus[] = [
  ...CANCELLABLE_STATUSES,
  'trip_started',
];

export function canTransition(from: OrderStatus, to: OrderStatus): boolean {
  return TRANSITIONS[from].includes(to);
}

export function nextStatuses(from: OrderStatus): readonly OrderStatus[] {
  return TRANSITIONS[from];
}

export function isOrderStatus(value: unknown): value is OrderStatus {
  return typeof value === 'string' && (ORDER_STATUSES as readonly string[]).includes(value);
}

export const SERVICE_TYPES = ['ojek', 'motor', 'car'] as const;
export type ServiceType = (typeof SERVICE_TYPES)[number];

/**
 * Jenis kendaraan yang dikenali sistem. Nilainya sama dengan yang disimpan di
 * `drivers.vehicle_type` (kolom teks bebas) dan yang dipilih di formulir pendaftaran driver.
 */
export const VEHICLE_TYPES = ['motor', 'car'] as const;
export type VehicleType = (typeof VEHICLE_TYPES)[number];

/**
 * Kendaraan yang melayani tiap jenis layanan — satu-satunya sumber kebenaran pencocokan
 * layanan↔kendaraan. Dipakai jalur penawaran (gelombang, siaran radius, snapshot) **dan**
 * penegakan saat pengambilan order, supaya order mobil tidak pernah sampai ke driver motor
 * (dan sebaliknya). Jangan menyalin peta ini di tempat lain.
 */
export const SERVICE_VEHICLE_TYPE: Record<ServiceType, VehicleType> = {
  ojek: 'motor',
  motor: 'motor',
  car: 'car',
};

/** Kendaraan yang dibutuhkan layanan ini; `null` untuk layanan yang tidak dikenal. */
export function vehicleTypeForService(serviceType: string): VehicleType | null {
  return (SERVICE_VEHICLE_TYPE as Record<string, VehicleType>)[serviceType] ?? null;
}

/** Semua layanan yang boleh dilayani satu jenis kendaraan (kebalikan peta di atas). */
export function serviceTypesForVehicle(vehicleType: string): ServiceType[] {
  return SERVICE_TYPES.filter((service) => SERVICE_VEHICLE_TYPE[service] === vehicleType);
}

/** Apakah layanan ini dilayani sistem — punya pasangan kendaraan yang dikenal. */
export function isOfferableServiceType(serviceType: string): boolean {
  return vehicleTypeForService(serviceType) !== null;
}

/** Apakah driver dengan kendaraan `vehicleType` boleh melayani order layanan `serviceType`. */
export function canVehicleServeService(vehicleType: string, serviceType: string): boolean {
  const required = vehicleTypeForService(serviceType);
  return required !== null && required === vehicleType;
}

/**
 * Status yang berarti "menunggu diambil driver". Dipakai sebagai satu-satunya definisi
 * "permintaan masuk": daftar staf, feed staf, dan feed tawaran driver membacanya dari sini.
 */
export const AVAILABLE_ORDER_STATUSES: readonly OrderStatus[] = ['pending', 'searching_driver'];

/**
 * Tahap order yang posisi drivernya relevan: driver sedang menuju penumpang atau mengantar.
 *
 * Satu definisi untuk dua pembaca yang harus sepakat — `updateDriverLocation` (event mana
 * yang disiarkan) dan snapshot rute dashboard (menampilkan posisi terakhir atau tidak).
 * Di luar tahap ini `drivers.last_lat` tetap berisi posisi terakhir drivernya, tetapi bukan
 * lagi posisi yang berhubungan dengan order itu; menampilkannya membuat order lama tampak
 * sedang berjalan.
 */
export const DRIVER_TRACKED_STATUSES: readonly OrderStatus[] = [
  'driver_assigned',
  'driver_arriving',
  'driver_arrived',
  'trip_started',
];

/**
 * Radius **bawaan** penawaran order ke driver (meter).
 *
 * Sejak butir #7 fase 2 angka efektifnya dibaca dari pengaturan dashboard
 * (`offer_settings.radius_meters`); konstanta ini hanya berlaku sebagai **fallback** bila baris
 * pengaturan belum ada atau gagal dibaca. Klien yang mengirim `?radius_meters=` eksplisit tetap
 * dihormati (nilai itu dipakai apa adanya, tidak menimpa pengaturan).
 */
export const DRIVER_OFFER_RADIUS_METERS = 10_000;

/**
 * Batas nilai radius yang boleh disimpan lewat dashboard (lihat `server/settings.service.ts`).
 * Atasnya disamakan dengan maksimum `radius_meters` yang boleh diminta klien pada snapshot
 * (`schemas/drivers.ts`) supaya tidak ada dua batas yang berbeda.
 */
export const DRIVER_OFFER_RADIUS_MIN_METERS = 1_000;
export const DRIVER_OFFER_RADIUS_MAX_METERS = 20_000;

/**
 * Lama jendela tawaran (detik) yang boleh disimpan lewat dashboard — berapa lama driver punya
 * waktu menerima order sebelum tawaran itu kedaluwarsa. Nilai efektifnya dibaca dari
 * `offer_settings.offer_window_seconds`; konstanta bawaan ada di
 * `server/settings.service.ts` (`DEFAULT_OFFER_ALLOCATION.window_seconds`).
 *
 * Batas bawah 5 detik menjaga tawaran tetap terbaca driver sebelum hilang; batas atas 120 detik
 * menjaga gelombang tawaran tidak menggantung terlalu lama sehingga penumpang menunggu tanpa
 * kabar.
 */
export const DRIVER_OFFER_WINDOW_MIN_SECONDS = 5;
export const DRIVER_OFFER_WINDOW_MAX_SECONDS = 120;

/** Order bisa diambil driver: belum ada driver dan statusnya masih menunggu. */
export function isAvailableOrder(status: OrderStatus, driverId: string | null): boolean {
  return driverId === null && AVAILABLE_ORDER_STATUSES.includes(status);
}

/**
 * Cara bayar yang **ditawarkan ke penumpang** saat memesan.
 *
 * Dipisah dari `PAYMENT_METHODS` karena penumpang hanya boleh memilih dua ini — nilai lain
 * di kolom `orders.payment_method` ditetapkan server.
 */
export const BOOKING_PAYMENT_METHODS = ['cash', 'connectpay'] as const;
export type BookingPaymentMethod = (typeof BOOKING_PAYMENT_METHODS)[number];

/**
 * Seluruh nilai yang sah untuk `orders.payment_method` (enum `payment_method` di database).
 *
 * `midtrans` **tidak pernah dipilih penumpang**: ia ditetapkan server ketika pembayaran sebuah
 * order benar-benar masuk lewat halaman pembayaran Midtrans (lihat
 * `settleOrderFromGatewayNotification`). Setelah itu uangnya dipegang platform — sama seperti
 * ConnectPay — sehingga penyelesaian order mengkredit driver `total − biaya layanan` dan
 * **tidak** mendebit saldo penumpang.
 */
export const PAYMENT_METHODS = [...BOOKING_PAYMENT_METHODS, 'midtrans'] as const;
export type PaymentMethodValue = (typeof PAYMENT_METHODS)[number];
