/**
 * Kontrak dompet penumpang untuk aplikasi customer (saldo + top up).
 *
 * Tinggal di `types/` (bukan di service) karena dipakai juga oleh lapisan endpoint dan
 * pengujian tanpa database — pola yang sama dengan `types/driver-money.ts`.
 *
 * Aplikasi penumpang butuh saldo, alur top up, dan riwayat mutasi (ledger). DTO mutasinya
 * sengaja tidak diduplikasi di sini: `WalletLedgerDTO` sudah tinggal di `server/dto.ts` dan
 * dipakai dashboard, jadi endpoint `/api/v1/wallet/ledger` memakai bentuk yang sama.
 */

/** Status satu niat top up. Tidak ada jalan kembali ke `pending` setelah diputuskan. */
export const CUSTOMER_TOPUP_STATUSES = ['pending', 'paid', 'expired', 'failed'] as const;
export type CustomerTopupStatus = (typeof CUSTOMER_TOPUP_STATUSES)[number];

export function isCustomerTopupStatus(value: unknown): value is CustomerTopupStatus {
  return (
    typeof value === 'string' && (CUSTOMER_TOPUP_STATUSES as readonly string[]).includes(value)
  );
}

/**
 * Batas nominal top up.
 *
 * Sama dengan batas driver dan dengan alasan yang sama: batas bawah menjaga agar satu top up
 * menghasilkan saldo yang berarti untuk membayar perjalanan, batas atas menjaga salah ketik
 * satu angka nol agar tidak menjadi tagihan yang tidak mungkin dibayar.
 */
export const CUSTOMER_TOPUP_MIN_AMOUNT = 10_000;
export const CUSTOMER_TOPUP_MAX_AMOUNT = 1_000_000;

/**
 * Saldo dompet penumpang + aturan top up yang berlaku.
 *
 * Aturan ikut dikirim di sini supaya aplikasi tidak menyalin batas nominalnya: satu angka yang
 * berubah di server tidak boleh membuat formulir di aplikasi memvalidasi aturan yang sudah
 * tidak berlaku lagi.
 */
export interface CustomerWalletDTO {
  user_id: string;
  balance: number;
  currency: 'IDR';
  topup: {
    /** `false` = gateway pembayaran belum dikonfigurasi; tombol top up harus mati. */
    available: boolean;
    min_amount: number;
    max_amount: number;
  };
}

/**
 * Satu niat top up seperti yang dilihat aplikasi.
 *
 * `payment_url` hanya ada selama statusnya masih `pending`. Aplikasi membukanya di peramban,
 * lalu memeriksa status setelah pengguna kembali — bukan dengan timer berkala.
 */
export interface CustomerTopUpIntentDTO {
  id: string;
  amount: number;
  status: CustomerTopupStatus;
  provider: string;
  payment_url: string | null;
  expires_at: string | null;
  paid_at: string | null;
  created_at: string;
}

/**
 * Satu niat top up dari sisi staf: identitas penumpangnya ikut.
 *
 * Bentuknya kembar dengan `DriverTopUpAdminDTO`, hanya nama kolomnya menyesuaikan dompet
 * penumpang (`customer_*`). `provider_ref` (token di dashboard penyedia) hanya ada di sini,
 * bukan di DTO aplikasi.
 */
export interface CustomerTopUpAdminDTO extends CustomerTopUpIntentDTO {
  user_id: string;
  customer_name: string;
  customer_phone: string;
  provider_ref: string | null;
  /**
   * Saldo dompet penumpang saat ini — bukan saldo saat baris ini dibuat.
   *
   * Ditampilkan berdampingan dengan nominal dan kolom aksi supaya staf yang menekan
   * **Sinkronkan** bisa langsung melihat hasilnya: pesan sukses saja pernah terbaca sebagai
   * "berhasil" padahal tidak ada angka yang berubah.
   */
  customer_balance: number;
}
