import type { OrderStatus } from '@/types/orders';
import type { RoutePoint } from '@/types/routes';

/**
 * Mesin pergerakan simulasi.
 *
 * Keputusan produk: **waktu jadi acuan, dan yang memegang jam adalah browser** — driver
 * bergerak 5 meter setiap 1 detik sampai tiba di tujuan. Karena itu seluruh aritmetika
 * pergerakan ada di sini sebagai fungsi murni tanpa DOM: browser hanya memanggil
 * `advanceAlongPath` sekali per detik, lalu mengirim posisinya ke server (yang menyimpan
 * dan menyiarkannya lewat kanal realtime). Server tidak pernah menebak posisi sendiri —
 * satu-satunya sumber posisi tetap laporan klien, sama seperti aplikasi driver asli.
 *
 * Berkas ini sengaja tidak mengimpor apa pun dari `@/server/**` supaya aman dibundel ke
 * browser sebagai island Vue.
 */

/**
 * Kecepatan simulasi **bawaan**: 5 meter per detik. Halaman `/simulasi` boleh mengubahnya
 * (kecepatan dinamis) dan menyimpannya di browser — lihat `clampSimulationSpeedMps`.
 */
export const SIMULATION_SPEED_MPS = 5;

/** Batas kecepatan yang boleh dipilih di halaman simulasi (meter/detik). */
export const SIMULATION_SPEED_MIN_MPS = 1;
export const SIMULATION_SPEED_MAX_MPS = 200;

/**
 * Membulatkan kecepatan yang diminta ke rentang yang sah; nilai tak masuk akal jatuh ke
 * bawaan. Dipakai halaman simulasi saat membaca setelan tersimpan di browser, supaya nilai
 * localStorage yang rusak (atau dari versi lama) tidak membuat driver melesat tak terkendali.
 */
export function clampSimulationSpeedMps(value: number): number {
  if (!Number.isFinite(value)) return SIMULATION_SPEED_MPS;
  return Math.min(Math.max(Math.round(value), SIMULATION_SPEED_MIN_MPS), SIMULATION_SPEED_MAX_MPS);
}

/** Satu langkah = satu detik. */
export const SIMULATION_TICK_MS = 1_000;
/**
 * Jarak sisa yang dianggap "sudah sampai". Rute nyata berakhir tepat di titik jemput,
 * tetapi pembulatan koordinat dan geometri jalan membuat sisa beberapa meter tetap
 * muncul; ambang ini mencegah simulasi berjalan selamanya mengejar nol.
 */
export const SIMULATION_ARRIVAL_METERS = 20;

/**
 * Irama laporan posisi ke server saat simulasi berjalan.
 *
 * Peta di halaman simulasi tetap digerakkan di browser tiap detik (itu animasi lokal),
 * tetapi **posisinya dilaporkan ke server tiap 5 detik** — irama yang sama dengan aplikasi
 * driver asli (lihat `docs/flutter_driver_app_prompt.md`). Inilah satu-satunya cara penumpang
 * "tahu sudah sampai mana": server menyimpan posisi itu lalu menyiarkannya sebagai
 * `driver.location` ke semua penyimak kanal order.
 *
 * Kenapa ada lagi setelah pernah dihapus: dulu laporannya tiap detik (1 permintaan/detik
 * selama perjalanan), dan yang salah bukan laporannya melainkan iramanya. Tanpa laporan sama
 * sekali, peta penumpang kehilangan satu-satunya sumber gerak — ikonnya diam di titik
 * terakhir walau socket-nya sehat. Laporan ini **data baru yang ditulis driver**, bukan
 * pertanyaan berulang ke server, jadi bukan polling.
 */
export const SIMULATION_REPORT_MS = 5_000;

/**
 * Apakah laporan posisi sudah waktunya dikirim?
 *
 * Tiba selalu dilaporkan (momen itulah yang mengubah status order), sedangkan di tengah
 * perjalanan cukup tiap [SIMULATION_REPORT_MS].
 */
export function simulationReportDue(input: {
  nowMs: number;
  lastReportMs: number;
  arrived: boolean;
}): boolean {
  if (input.arrived) return true;

  return input.nowMs - input.lastReportMs >= SIMULATION_REPORT_MS;
}

/** Panjang kumulatif tiap verteks (meter). Indeks ke-0 selalu 0. */
export function pathCumulativeMeters(points: readonly RoutePoint[]): number[] {
  const cumulative: number[] = [0];

  for (let index = 1; index < points.length; index += 1) {
    const previous = points[index - 1];
    const current = points[index];
    if (!previous || !current) continue;

    cumulative.push((cumulative[index - 1] ?? 0) + metersBetween(previous, current));
  }

  return cumulative;
}

/** Titik pada jarak tertentu di sepanjang polyline (interpolasi linear per segmen). */
export function pointAtDistance(
  points: readonly RoutePoint[],
  cumulative: readonly number[],
  meters: number,
): RoutePoint {
  const first = points[0];
  if (!first) return { lat: 0, lng: 0 };
  if (points.length === 1 || meters <= 0) return { ...first };

  const total = cumulative[cumulative.length - 1] ?? 0;
  if (meters >= total) return { ...(points[points.length - 1] as RoutePoint) };

  let index = 1;
  while (index < cumulative.length - 1 && (cumulative[index] ?? 0) < meters) index += 1;

  const from = points[index - 1];
  const to = points[index];
  const fromDistance = cumulative[index - 1] ?? 0;
  const toDistance = cumulative[index] ?? fromDistance;
  const segment = toDistance - fromDistance;

  if (!from || !to || segment <= 0) return { ...(from ?? first) };

  const ratio = Math.min(Math.max((meters - fromDistance) / segment, 0), 1);

  return {
    lat: from.lat + ratio * (to.lat - from.lat),
    lng: from.lng + ratio * (to.lng - from.lng),
  };
}

export interface SimulationAdvance {
  point: RoutePoint;
  traveled_meters: number;
  remaining_meters: number;
  total_meters: number;
  /** true = sudah tiba (sisa ≤ SIMULATION_ARRIVAL_METERS). */
  arrived: boolean;
}

/**
 * Satu langkah pergerakan: maju `meters` meter dari `traveledMeters` di sepanjang rute.
 * Idempoten pada ujung rute — melewati total tidak pernah menghasilkan posisi di luar
 * polyline, jadi timer yang telat/menggandakan langkah tidak membuat marker melompat.
 */
export function advanceAlongPath(input: {
  points: readonly RoutePoint[];
  traveledMeters: number;
  meters: number;
}): SimulationAdvance {
  const cumulative = pathCumulativeMeters(input.points);
  const total = cumulative[cumulative.length - 1] ?? 0;
  const traveled = Math.min(Math.max(input.traveledMeters + input.meters, 0), total);
  const remaining = Math.max(total - traveled, 0);

  return {
    point: pointAtDistance(input.points, cumulative, traveled),
    traveled_meters: traveled,
    remaining_meters: remaining,
    total_meters: total,
    arrived: remaining <= SIMULATION_ARRIVAL_METERS,
  };
}

/** Jarak meter antar dua koordinat (proyeksi datar lokal — cukup untuk skala kota). */
function metersBetween(from: RoutePoint, to: RoutePoint): number {
  const metersPerDegreeLat = 111_195;
  const metersPerDegreeLng = 111_320 * Math.cos((from.lat * Math.PI) / 180);

  return Math.hypot(
    (to.lat - from.lat) * metersPerDegreeLat,
    (to.lng - from.lng) * metersPerDegreeLng,
  );
}

export interface SimulationStepDefinition {
  id: number;
  title: string;
  description: string;
}

/** Tujuh langkah simulasi sesuai urutan flow produk. */
export const SIMULATION_STEPS: readonly SimulationStepDefinition[] = [
  {
    id: 1,
    title: 'Permintaan penumpang',
    description:
      'Permintaan perjalanan datang dari aplikasi penumpang di ponselnya — staf mengambil salah satu yang menunggu.',
  },
  {
    id: 2,
    title: 'Pilih driver & titik awal',
    description: 'Tentukan driver beserta titik awalnya, lalu ACC permintaan penumpang.',
  },
  {
    id: 3,
    title: 'Driver menuju titik jemput',
    description: 'Driver berjalan otomatis (kecepatannya bisa diatur) sampai tiba di titik jemput.',
  },
  {
    id: 4,
    title: 'Konfirmasi penjemputan',
    description: 'Driver menekan "sudah sampai di titik jemput" — pengantaran dimulai.',
  },
  {
    id: 5,
    title: 'Konfirmasi menuju tujuan',
    description: 'Perjalanan menuju titik tujuan dimulai dan berjalan otomatis seperti tadi.',
  },
  {
    id: 6,
    title: 'Selesaikan perjalanan',
    description:
      'ConnectPay: saldo penumpang terpotong & saldo driver bertambah. Tunai: saldo driver dipotong biaya layanan.',
  },
  {
    id: 7,
    title: 'Ringkasan uang',
    description: 'Saldo penumpang dan driver setelah perjalanan selesai.',
  },
];

/**
 * Tahap simulasi diturunkan dari status order — satu sumber dengan state machine order,
 * jadi tombol yang tampil tidak pernah bertentangan dengan transisi yang sah.
 */
export type SimulationStage =
  'assign' | 'to_pickup' | 'pickup' | 'to_drop' | 'settled' | 'cancelled';

export function simulationStageForStatus(status: OrderStatus): SimulationStage {
  switch (status) {
    case 'pending':
    case 'searching_driver':
      return 'assign';
    case 'driver_assigned':
    case 'driver_arriving':
      return 'to_pickup';
    case 'driver_arrived':
      return 'pickup';
    case 'trip_started':
      return 'to_drop';
    case 'completed':
      return 'settled';
    case 'cancelled':
      return 'cancelled';
  }
}

/** Nomor langkah yang sedang berjalan untuk sebuah tahap (null = sudah tidak berjalan). */
export function simulationStepNumber(stage: SimulationStage): number | null {
  switch (stage) {
    case 'assign':
      return 2;
    case 'to_pickup':
      return 3;
    case 'pickup':
      return 4;
    case 'to_drop':
      return 5;
    case 'settled':
      return 7;
    case 'cancelled':
      return null;
  }
}

/** Driver masih boleh digerakkan pada tahap ini. */
export function stageAllowsMovement(stage: SimulationStage): boolean {
  return stage === 'to_pickup' || stage === 'to_drop';
}

/** Langkah 6 (penyelesaian uang) sudah bisa ditekan. */
export function stageAllowsSettlement(stage: SimulationStage): boolean {
  return stage === 'to_drop';
}
