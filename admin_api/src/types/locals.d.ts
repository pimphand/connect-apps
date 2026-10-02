/// <reference types="astro/client" />

declare namespace App {
  interface Locals {
    requestId: string;
    staff: import('@/lib/auth/session').StaffPrincipal | null;
    /**
     * Pesan sekali-tampil yang sudah **diambil dan dihapus** di middleware.
     *
     * Sengaja tidak dibaca di komponen: pada Cloudflare, cookie yang dihapus saat komponen
     * dirender bisa datang setelah header response ter-flush, sehingga penghapusannya hilang
     * dan pesan muncul lagi di setiap muat ulang. Middleware berjalan sebelum render, jadi
     * `Set-Cookie` penghapusnya pasti ikut terkirim.
     */
    flash: import('@/lib/flash').Flash | null;
    // Catatan: `locals.runtime` (env/cf/caches) dihapus di Astro 6.
    // Binding Cloudflare diambil dari `import { env } from 'cloudflare:workers'`.
  }
}
