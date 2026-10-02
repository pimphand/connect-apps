import type { CustomerTopupStatus } from '@/types/customer-money';
import type { DriverTopupStatus } from '@/types/driver-money';
import type { OrderStatus } from '@/types/orders';

/**
 * Makna warna badge di seluruh dashboard. Satu nada = satu arti, jadi warna yang sama
 * tidak pernah berarti dua hal berbeda:
 * - `success`  : selesai / aktif / lunas (aman)
 * - `warning`  : menunggu / butuh perhatian staf
 * - `info`     : sedang berjalan / proses di tangan pihak lain
 * - `destructive`: dibatalkan / gagal / diblokir
 * - `primary`  : perjalanan penumpang sedang berlangsung
 * - `muted`    : tidak aktif / netral
 */
export type StatusTone = 'success' | 'warning' | 'info' | 'destructive' | 'muted' | 'primary';

/** Kelas token Tailwind per nada — dipakai satu komponen badge, bukan ditulis ulang per halaman. */
export const STATUS_TONE_CLASSES: Record<StatusTone, string> = {
  success: 'bg-success text-success-foreground',
  warning: 'bg-warning text-warning-foreground',
  info: 'bg-info text-info-foreground',
  destructive: 'bg-destructive text-destructive-foreground',
  primary: 'bg-primary text-primary-foreground',
  muted: 'bg-muted text-muted-foreground',
};

export interface OrderStatusPresentation {
  label: string;
  /** Nada warna semantik, bukan kelas mentah. */
  tone: StatusTone;
  /** Dipakai legenda/timeline untuk menunjukkan status akhir. */
  terminal: boolean;
}

/**
 * Satu-satunya pemetaan status order -> label/tona. Komponen badge dan halaman
 * dashboard mengimpor dari sini, tidak menulis ulang map-nya.
 */
const PRESENTATION: Record<OrderStatus, OrderStatusPresentation> = {
  pending: { label: 'Menunggu', tone: 'muted', terminal: false },
  searching_driver: { label: 'Mencari driver', tone: 'warning', terminal: false },
  driver_assigned: { label: 'Driver ditugaskan', tone: 'info', terminal: false },
  driver_arriving: { label: 'Driver menuju lokasi', tone: 'info', terminal: false },
  driver_arrived: { label: 'Driver tiba', tone: 'info', terminal: false },
  trip_started: { label: 'Dalam perjalanan', tone: 'primary', terminal: false },
  completed: { label: 'Selesai', tone: 'success', terminal: true },
  cancelled: { label: 'Dibatalkan', tone: 'destructive', terminal: true },
};

export function orderStatusPresentation(status: OrderStatus): OrderStatusPresentation {
  return PRESENTATION[status];
}

export function orderStatusLabel(status: OrderStatus): string {
  return PRESENTATION[status].label;
}

export const ACTOR_TYPE_LABELS: Record<string, string> = {
  customer: 'Penumpang',
  driver: 'Driver',
  ops: 'Tim ops',
  admin: 'Admin',
  system: 'Sistem',
};

export const PAYMENT_METHOD_LABELS: Record<string, string> = {
  cash: 'Tunai',
  connectpay: 'ConnectPay',
  // Ditulis server saat pembayaran order benar-benar masuk lewat halaman Midtrans.
  midtrans: 'Midtrans',
};

export const PAYMENT_STATUS_LABELS: Record<string, string> = {
  pending: 'Menunggu',
  paid: 'Dibayar',
  failed: 'Gagal',
  refunded: 'Direfund',
};

export const SERVICE_TYPE_LABELS: Record<string, string> = {
  ojek: 'Ojek',
  motor: 'Motor',
  car: 'Mobil',
};

export const DRIVER_STATUS_LABELS: Record<string, string> = {
  pending: 'Menunggu verifikasi',
  active: 'Aktif',
  suspended: 'Disuspend',
};

export const VOUCHER_TYPE_LABELS: Record<string, string> = {
  fixed: 'Potongan tetap',
  percent: 'Persentase',
};

export const USER_STATUS_LABELS: Record<string, string> = {
  active: 'Aktif',
  blocked: 'Diblokir',
};

/** Nada warna status driver: menunggu verifikasi = butuh perhatian, aktif = aman. */
export const DRIVER_STATUS_TONES: Record<string, StatusTone> = {
  pending: 'warning',
  active: 'success',
  suspended: 'destructive',
};

export const USER_STATUS_TONES: Record<string, StatusTone> = {
  active: 'success',
  blocked: 'destructive',
};

export const PAYMENT_STATUS_TONES: Record<string, StatusTone> = {
  pending: 'warning',
  paid: 'success',
  failed: 'destructive',
  refunded: 'info',
};

/** Online/offline di tabel driver memakai arti yang sama dengan status lain. */
export const ONLINE_TONES: Record<'online' | 'offline', StatusTone> = {
  online: 'success',
  offline: 'muted',
};

/** Alasan mutasi saldo ConnectPay penumpang (kode DB -> teks Indonesia). */
export const WALLET_REASON_LABELS: Record<string, string> = {
  topup: 'Top up saldo',
  order_payment: 'Pembayaran order',
  refund: 'Refund',
  adjustment: 'Penyesuaian',
};

/** Label aksi audit log; kode teknis tetap ditampilkan sebagai baris kecil di tabel. */
export const AUDIT_ACTION_LABELS: Record<string, string> = {
  'order.assign': 'Tugaskan driver',
  'order.cancel': 'Batalkan order',
  'order.note': 'Tambah catatan',
  'order.payment_link': 'Buat link pembayaran',
  'order.status_change': 'Ubah status order',
  'order.simulate_attach': 'Simulasi: ambil permintaan',
  'order.simulate_create': 'Simulasi: buat order',
  'order.simulate_pickup': 'Simulasi: konfirmasi jemput',
  'order.simulate_complete': 'Simulasi: selesaikan order',
  'order.simulate_message': 'Simulasi: kirim pesan penumpang',
  'driver.simulate_state': 'Simulasi: ubah status driver',
  'driver.push_test': 'Uji notifikasi driver',
  'driver.wallet_topup': 'Tambah saldo driver',
  'driver.topup_sync': 'Sinkronkan top up driver',
  'customer.topup_sync': 'Sinkronkan top up penumpang',
  'customer.wallet_topup': 'Tambah saldo penumpang',
  'driver.verify_document': 'Verifikasi dokumen driver',
  'driver.reject_document': 'Tolak dokumen driver',
  'driver.suspend': 'Suspend driver',
  'driver.activate': 'Aktifkan driver',
  'driver.update_photo': 'Perbarui foto driver',
  'driver.remove_photo': 'Hapus foto driver',
  'customer.block': 'Blokir penumpang',
  'customer.unblock': 'Buka blokir penumpang',
  'payment.refund': 'Refund pembayaran',
  'voucher.create': 'Buat voucher',
  'voucher.update': 'Ubah voucher',
  'fare.update': 'Ubah tarif',
  'settings.update': 'Ubah pengaturan',
  'staff.create': 'Buat akun staff',
  'staff.revoke': 'Cabut akun staff',
  'staff.login': 'Staff masuk',
  'staff.login_failed': 'Gagal masuk staff',
  'permission.denied': 'Izin ditolak',
};

/** Jenis entitas yang muncul di audit log. */
export const AUDIT_ENTITY_TYPE_LABELS: Record<string, string> = {
  order: 'Order',
  driver: 'Driver',
  user: 'Penumpang',
  payment: 'Pembayaran',
  voucher: 'Voucher',
  fare_config: 'Konfigurasi tarif',
  offer_settings: 'Pengaturan radius',
  driver_topup_intent: 'Top up driver',
  customer_topup_intent: 'Top up penumpang',
  staff_user: 'Akun staff',
  session: 'Sesi',
};

/**
 * Label & warna status niat top up, satu tempat seperti status order.
 *
 * `pending` dibaca "Menunggu pembayaran", bukan "Tertunda": yang ditunggu adalah pembayaran.
 */
export const DRIVER_TOPUP_STATUS_PRESENTATION: Record<
  DriverTopupStatus,
  { label: string; tone: StatusTone }
> = {
  pending: { label: 'Menunggu pembayaran', tone: 'warning' },
  paid: { label: 'Lunas', tone: 'success' },
  expired: { label: 'Kedaluwarsa', tone: 'muted' },
  failed: { label: 'Gagal', tone: 'destructive' },
};

/**
 * Label top up penumpang. Statusnya sama persis dengan driver (`pending|paid|expired|failed`),
 * jadi pemetaannya memakai objek yang sama alih-alih disalin — dua daftar kembar pasti
 * menyimpang suatu saat.
 */
export const CUSTOMER_TOPUP_STATUS_PRESENTATION: Record<
  CustomerTopupStatus,
  { label: string; tone: StatusTone }
> = DRIVER_TOPUP_STATUS_PRESENTATION;
