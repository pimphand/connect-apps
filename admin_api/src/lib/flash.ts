import type { AstroCookies } from 'astro';

export type FlashKind = 'success' | 'error';

export interface Flash {
  kind: FlashKind;
  message: string;
}

/** Pesan sukses per kode aksi (dipakai ?ok=<kode>). */
const SUCCESS_MESSAGES: Record<string, string> = {
  'order.assigned': 'Driver berhasil ditugaskan ke order ini.',
  'order.cancelled': 'Order dibatalkan. Alasan dan pelakunya tercatat di audit log.',
  'order.note': 'Catatan internal ditambahkan.',
  'order.payment_link': 'Link pembayaran Midtrans dibuat dan disimpan di order ini.',
  'driver.document_verified': 'Dokumen driver diverifikasi.',
  'driver.document_rejected': 'Dokumen driver ditolak.',
  'driver.photo_updated': 'Foto profil driver diperbarui.',
  'driver.photo_removed': 'Foto profil driver dihapus. Aplikasi menampilkan avatar bawaan.',
  'driver.suspended': 'Driver disuspend dan tidak menerima order baru.',
  'driver.activated': 'Driver diaktifkan kembali.',
  'customer.blocked': 'Akun penumpang diblokir.',
  'customer.unblocked': 'Blokir akun penumpang dibuka.',
  'voucher.created': 'Voucher dibuat.',
  'voucher.updated': 'Perubahan voucher disimpan.',
  'fare.created': 'Konfigurasi tarif baru disimpan.',
  'settings.radius_updated': 'Radius tawaran disimpan dan langsung berlaku.',
  'settings.window_updated': 'Lama waktu driver menerima order disimpan dan berlaku untuk tawaran berikutnya.',
  'payment.refunded': 'Refund diproses dan tercatat di audit log.',
  'driver.topup_credited': 'Pembayaran diterima. Saldo driver sudah ditambahkan.',
  'driver.topup_already_settled': 'Top up ini sudah diproses sebelumnya.',
  'driver.topup_expired': 'Tagihan kedaluwarsa di penyedia. Status diperbarui.',
  'driver.topup_failed': 'Pembayaran gagal di penyedia. Status diperbarui.',
  'driver.topup_synced': 'Status diperiksa ke penyedia. Saldo tidak berubah.',
  'customer.topup_credited': 'Pembayaran diterima. Saldo penumpang sudah ditambahkan.',
  'customer.topup_already_settled': 'Top up ini sudah diproses sebelumnya.',
  'customer.topup_expired': 'Tagihan kedaluwarsa di penyedia. Status diperbarui.',
  'customer.topup_failed': 'Pembayaran gagal di penyedia. Status diperbarui.',
  'customer.topup_synced': 'Status diperiksa ke penyedia. Saldo tidak berubah.',
  'staff.activated': 'Akun staff diaktifkan.',
  'staff.deactivated': 'Akun staff dinonaktifkan dan sesinya dicabut.',
};

/** Pesan error per kode AppError (dipakai ?error=<code>). */
const ERROR_MESSAGES: Record<string, string> = {
  VALIDATION_ERROR: 'Data yang dikirim belum lengkap atau tidak valid. Periksa kembali isian Anda.',
  FORBIDDEN: 'Anda tidak punya izin untuk aksi ini.',
  NOT_FOUND: 'Data yang Anda cari tidak ditemukan. Muat ulang daftar.',
  UNAUTHENTICATED: 'Sesi Anda berakhir. Silakan masuk kembali.',
  LOGIN_FAILED: 'Email atau kata sandi tidak sesuai.',
  ACCOUNT_LOCKED: 'Akun terkunci sementara setelah 5 kali gagal masuk. Coba lagi sekitar 15 menit lagi.',
  ACCOUNT_BLOCKED: 'Akun ini diblokir. Hubungi dukungan Connect.',
  STAFF_INACTIVE: 'Akun ini tidak bisa dipakai lagi. Hubungi admin.',
  EMAIL_TAKEN: 'Email ini sudah terdaftar.',
  PHONE_TAKEN: 'Nomor telepon ini sudah terdaftar.',
  ORDER_INVALID_STATUS: 'Order pada tahap ini tidak bisa diubah. Muat ulang halaman order.',
  ORDER_STATUS_CHANGED: 'Status order sudah berubah oleh proses lain. Muat ulang halaman.',
  ORDER_PAYMENT_NOT_ALLOWED:
    'Order yang sudah selesai atau dibatalkan tidak perlu link pembayaran.',
  DRIVER_NOT_ACTIVE: 'Driver ini belum aktif atau sedang disuspend.',
  DRIVER_PHOTO_ADMIN_ONLY:
    'Foto profil diatur admin, tidak bisa diganti dari aplikasi driver.',
  PAYLOAD_TOO_LARGE: 'Ukuran berkas melebihi batas yang diizinkan.',
  DRIVER_ALREADY_SUSPENDED: 'Driver ini sudah disuspend.',
  DOCUMENT_ALREADY_VERIFIED: 'Dokumen ini sudah diverifikasi sebelumnya.',
  REJECTION_REASON_REQUIRED: 'Alasan penolakan wajib diisi.',
  REASON_REQUIRED: 'Alasan wajib diisi.',
  CUSTOMER_ALREADY_BLOCKED: 'Akun ini sudah diblokir.',
  CUSTOMER_NOT_BLOCKED: 'Akun ini tidak sedang diblokir.',
  VOUCHER_CODE_TAKEN: 'Kode voucher ini sudah dipakai. Gunakan kode lain.',
  VOUCHER_NOT_APPLICABLE: 'Voucher tidak berlaku untuk transaksi ini.',
  REFUND_NOT_ALLOWED: 'Hanya transaksi berstatus dibayar yang bisa direfund.',
  REFUND_AMOUNT_INVALID: 'Nominal refund harus antara Rp1 dan nilai transaksi.',
  OFFER_RADIUS_INVALID: 'Radius tawaran di luar batas yang diizinkan.',
  OFFER_WINDOW_INVALID: 'Lama waktu driver menerima order di luar batas yang diizinkan.',
  STAFF_STATUS_UNCHANGED: 'Status akun ini sudah sesuai.',
  STAFF_SELF_DEACTIVATION: 'Anda tidak bisa menonaktifkan akun sendiri.',
  STAFF_EMAIL_TAKEN: 'Email staff ini sudah terdaftar.',
  INVALID_CURSOR: 'Penanda halaman tidak valid. Muat ulang daftar.',
  PAYMENT_GATEWAY_UNAVAILABLE: 'Gateway pembayaran belum dikonfigurasi.',
  PAYMENT_GATEWAY_AUTH_FAILED: 'Kunci Midtrans ditolak penyedia. Pasang server key yang benar.',
  PAYMENT_GATEWAY_ERROR: 'Penyedia pembayaran tidak bisa dihubungi. Coba lagi.',
  INVALID_SIGNATURE: 'Balasan penyedia tidak valid. Status tidak diubah.',
  TOPUP_AMOUNT_MISMATCH:
    'Nominal penyedia berbeda dengan tagihan. Saldo tidak diubah, periksa manual.',
  TOPUP_NOT_PENDING: 'Top up ini sudah selesai.',
};

export function successMessage(code: string): string | null {
  return SUCCESS_MESSAGES[code] ?? null;
}

export function errorMessage(code: string): string {
  return ERROR_MESSAGES[code] ?? 'Aksi gagal dijalankan. Coba lagi sebentar lagi.';
}

/**
 * Pesan sekali-tampil dibawa lewat **cookie**, bukan query string.
 *
 * Sebelumnya kode aksi ditempel di URL (`?ok=order.note`, `?error=NOT_FOUND`). Konsekuensinya
 * pesan itu ikut di setiap muat ulang, bookmark, dan kirim-ulang tautan — staf melihat
 * "Penyedia pembayaran tidak bisa dihubungi" terus-menerus padahal aksinya sudah lama selesai.
 * Cookie dibaca sekali lalu dihapus, jadi muat ulang sudah bersih.
 */
const FLASH_COOKIE = 'connect_admin_flash';

/** Cukup untuk satu perpindahan halaman; lebih dari itu justru menghidupkan lagi pesan lama. */
const FLASH_MAX_AGE_SECONDS = 60;

/** Nilai cookie: `success:order.note` atau `error:NOT_FOUND` (tanpa tanda tangan; bukan rahasia). */
export function flashCookie(kind: FlashKind, code: string, secure: boolean): string {
  const attributes = [
    `${FLASH_COOKIE}=${encodeURIComponent(`${kind}:${code}`)}`,
    'Path=/',
    `Max-Age=${FLASH_MAX_AGE_SECONDS}`,
    'HttpOnly',
    'SameSite=Lax',
  ];

  if (secure) attributes.push('Secure');
  return attributes.join('; ');
}

/**
 * Membaca pesan lalu **menghapusnya** dari cookie.
 *
 * Penghapusan dilakukan apa pun isi cookie-nya, jadi pesan yang tidak dikenal pun tidak
 * tertinggal dan tidak mencoba tampil lagi di muat ulang berikutnya.
 */
export function consumeFlash(cookies: AstroCookies): Flash | null {
  const raw = cookies.get(FLASH_COOKIE)?.value;
  if (!raw) return null;

  cookies.delete(FLASH_COOKIE, { path: '/' });

  const separator = raw.indexOf(':');
  if (separator < 0) return null;

  const kind = raw.slice(0, separator);
  const code = raw.slice(separator + 1);

  if (kind === 'error') return { kind, message: errorMessage(code) };

  if (kind === 'success') {
    const message = successMessage(code);
    return message ? { kind, message } : null;
  }

  return null;
}
