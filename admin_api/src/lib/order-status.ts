import type { DriverTopupStatus } from '@/types/driver-money';
import type { OrderStatus } from '@/types/orders';

export interface OrderStatusPresentation {
  label: string;
  /** Warna token Tailwind, bukan hex. */
  className: string;
  /** Dipakai legenda/timeline untuk menunjukkan status akhir. */
  terminal: boolean;
}

/**
 * Satu-satunya pemetaan status order -> label/warna. Komponen badge dan halaman
 * dashboard mengimpor dari sini, tidak menulis ulang map-nya.
 */
const PRESENTATION: Record<OrderStatus, OrderStatusPresentation> = {
  pending: { label: 'Menunggu', className: 'bg-muted text-muted-foreground', terminal: false },
  searching_driver: {
    label: 'Mencari driver',
    className: 'bg-warning text-warning-foreground',
    terminal: false,
  },
  driver_assigned: { label: 'Driver ditugaskan', className: 'bg-info text-info-foreground', terminal: false },
  driver_arriving: {
    label: 'Driver menuju lokasi',
    className: 'bg-info text-info-foreground',
    terminal: false,
  },
  driver_arrived: { label: 'Driver tiba', className: 'bg-info text-info-foreground', terminal: false },
  trip_started: { label: 'Dalam perjalanan', className: 'bg-primary text-primary-foreground', terminal: false },
  completed: { label: 'Selesai', className: 'bg-success text-success-foreground', terminal: true },
  cancelled: { label: 'Dibatalkan', className: 'bg-destructive text-destructive-foreground', terminal: true },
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

/**
 * Label & warna status niat top up, satu tempat seperti status order.
 *
 * `pending` dibaca "Menunggu pembayaran", bukan "Tertunda": yang ditunggu adalah pembayaran.
 */
export const DRIVER_TOPUP_STATUS_PRESENTATION: Record<
  DriverTopupStatus,
  { label: string; className: string }
> = {
  pending: { label: 'Menunggu pembayaran', className: 'bg-warning text-warning-foreground' },
  paid: { label: 'Lunas', className: 'bg-success text-success-foreground' },
  expired: { label: 'Kedaluwarsa', className: 'bg-muted text-muted-foreground' },
  failed: { label: 'Gagal', className: 'bg-destructive text-destructive-foreground' },
};
