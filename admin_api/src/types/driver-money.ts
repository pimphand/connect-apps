/**
 * Kontrak dompet driver untuk aplikasi driver (saldo, mutasi, top up).
 *
 * Tinggal di `types/` (bukan di `server/driver-wallet.service.ts`) karena dipakai juga
 * oleh lapisan DTO dan pengujian tanpa database — pola yang sama dengan `types/chat.ts`.
 */

/** Status satu niat top up. Tidak ada jalan kembali ke `pending` setelah diputuskan. */
export const DRIVER_TOPUP_STATUSES = ['pending', 'paid', 'expired', 'failed'] as const;
export type DriverTopupStatus = (typeof DRIVER_TOPUP_STATUSES)[number];

export function isDriverTopupStatus(value: unknown): value is DriverTopupStatus {
  return typeof value === 'string' && (DRIVER_TOPUP_STATUSES as readonly string[]).includes(value);
}

/**
 * Batas nominal top up.
 *
 * Batas bawah 10.000 dipilih karena biaya layanan per perjalanan berada di orde ribuan
 * rupiah: nominal di bawah itu hanya menghasilkan mutasi receh dan membuat driver menekan
 * tombol top up berkali-kali. Batas atas 1.000.000 bukan batas teknis gateway, melainkan
 * penjaga salah ketik — tanpa itu satu angka kelebihan nol jadi tagihan yang tidak mungkin
 * dibayar, dan uangnya menggantung sampai kedaluwarsa.
 */
export const DRIVER_TOPUP_MIN_AMOUNT = 10_000;
export const DRIVER_TOPUP_MAX_AMOUNT = 1_000_000;

/** Berapa lama halaman pembayaran berlaku, dalam menit. */
export const DRIVER_TOPUP_EXPIRY_MINUTES = 60;

/**
 * Saldo minimum yang harus dimiliki driver sebelum boleh **Online**.
 *
 * Alasannya bukan administratif: order tunai menagih biaya layanan ke saldo driver, dan
 * penagihan yang gagal baru ketahuan di ujung perjalanan — saat penumpang sudah diantar.
 * Menahan driver di Offline sampai saldonya cukup membuat masalah itu muncul sebelum
 * perjalanan dimulai, bukan sesudahnya.
 */
export const DRIVER_MIN_BALANCE_TO_ONLINE = 10_000;

/**
 * Saldo dompet driver. `balance` dalam rupiah utuh.
 *
 * Aturan top up ikut dikirim di sini supaya aplikasi tidak perlu menyalin batas nominalnya:
 * satu angka yang berubah di server tidak boleh membuat formulir di aplikasi memvalidasi
 * aturan yang sudah tidak berlaku lagi.
 */
export interface DriverWalletDTO {
  driver_id: string;
  balance: number;
  currency: 'IDR';
  /**
   * Saldo minimum untuk boleh Online. Dikirim bersama saldo supaya aplikasi bisa menjelaskan
   * syaratnya sebelum tombolnya ditekan, bukan hanya menampilkan penolakan server.
   */
  min_online_balance: number;
  topup: {
    /** `false` = gateway pembayaran belum dikonfigurasi; tombol top up harus mati. */
    available: boolean;
    min_amount: number;
    max_amount: number;
  };
}

/** Satu baris mutasi saldo driver (append-only). */
export interface DriverLedgerEntryDTO {
  id: string;
  /** Positif = saldo bertambah, negatif = berkurang. */
  delta: number;
  /** `trip_earning` | `platform_fee` | `topup` | `adjustment`. */
  reason: string;
  ref_order_id: string | null;
  balance_after: number;
  created_at: string;
}

/**
 * Satu niat top up seperti yang dilihat aplikasi.
 *
 * `payment_url` hanya ada selama statusnya masih `pending`. Aplikasi membukanya di
 * peramban, lalu memeriksa status setelah pengguna kembali — bukan dengan timer berkala.
 */
export interface DriverTopUpIntentDTO {
  id: string;
  amount: number;
  status: DriverTopupStatus;
  provider: string;
  payment_url: string | null;
  expires_at: string | null;
  paid_at: string | null;
  created_at: string;
}

/**
 * Satu niat top up dari sisi staf: identitas drivernya ikut.
 *
 * `provider_ref` (token di dashboard penyedia) hanya ada di sini, bukan di DTO aplikasi.
 */
export interface DriverTopUpAdminDTO extends DriverTopUpIntentDTO {
  driver_id: string;
  driver_name: string;
  driver_phone: string;
  provider_ref: string | null;
  /**
   * Saldo dompet driver saat ini — bukan saldo saat baris ini dibuat.
   *
   * Ditampilkan berdampingan dengan nominal dan kolom aksi supaya staf yang menekan
   * **Sinkronkan** bisa langsung melihat hasilnya: pesan sukses saja pernah terbaca sebagai
   * "berhasil" padahal tidak ada angka yang berubah.
   */
  driver_balance: number;
}
