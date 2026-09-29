import type { OrderStatus } from './orders';

/**
 * Kontrak permintaan perjalanan untuk halaman simulasi.
 *
 * Tinggal di `types/` (bukan di `server/simulation.service.ts`) karena dipakai **tiga**
 * pihak sekaligus: endpoint daftar, kanal feed staf (payload event), dan island Vue.
 * Kalau tipe ini tinggal di service, `realtime/` harus mengimpor lapisan server —
 * arah dependensi yang salah.
 */
export interface SimulationRequestDTO {
  id: string;
  code: string;
  status: OrderStatus;
  service_type: string;
  payment_method: string;
  total: number;
  distance_meters: number;
  customer: { id: string; name: string; phone: string };
  pickup: { address: string; lat: number; lng: number };
  drop: { address: string; lat: number; lng: number };
  created_at: string;
  /**
   * Sudah berapa detik penumpang menunggu, dihitung saat DTO dibuat.
   *
   * Hanya relevan untuk snapshot (`GET /simulation/requests`): klien yang memakai kanal
   * menghitung sendiri dari `created_at`, jadi tidak perlu ada yang menyegarkan angka ini
   * berkala.
   */
  waiting_seconds: number;
}

/** Kenapa sebuah permintaan hilang dari daftar permintaan masuk. */
export type SimulationRequestRemovalReason = 'assigned' | 'cancelled';
