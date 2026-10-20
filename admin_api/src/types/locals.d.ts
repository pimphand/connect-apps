/// <reference types="astro/client" />

declare namespace App {
  interface Locals {
    requestId: string;
    staff: import('@/lib/auth/session').StaffPrincipal | null;
    /**
     * Pesan sekali-tampil yang sudah **diambil dan dihapus** di middleware.
     *
     * Sengaja tidak dibaca di komponen: cookie yang dihapus setelah response mulai
     * dikirim bisa kehilangan `Set-Cookie`-nya, sehingga pesan muncul lagi di setiap muat
     * ulang. Middleware berjalan sebelum render, jadi penghapusnya pasti ikut terkirim.
     */
    flash: import('@/lib/flash').Flash | null;
    // Tidak ada `locals.runtime`: konfigurasi & koneksi database datang dari environment
    // proses (`src/env.ts`, `src/db/client.ts`).
  }
}
