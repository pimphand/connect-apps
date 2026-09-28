// @ts-check
import { defineConfig } from 'astro/config';
import vue from '@astrojs/vue';
import tailwindcss from '@tailwindcss/vite';
import cloudflare from '@astrojs/cloudflare';

export default defineConfig({
  output: 'server',
  // Adapter Cloudflare: dev & build lewat @cloudflare/vite-plugin.
  // Binding dari wrangler.jsonc (HYPERDRIVE, ASSETS) terbaca otomatis di `astro dev`.
  adapter: cloudflare({
    // Tidak ada <Image>/astro:assets di proyek ini; lewati transformasi gambar Cloudflare.
    imageService: 'passthrough',
  }),
  integrations: [vue()],
  // cast: bun menaruh dua copy fisik vite (astro nested) — tipenya identik tapi path berbeda, jadi TS menganggapnya type berbeda.
  vite: { plugins: [/** @type {any} */ (tailwindcss())] },
  // Default Astro 7 memakai aturan whitespace JSX ('jsx') yang membuang spasi antar inline
  // element; kembalikan perilaku lama supaya tampilan dashboard tidak berubah.
  compressHTML: true,
  security: {
    checkOrigin: true, // proteksi CSRF untuk request on-demand
    // CSP hanya origin sendiri; di Astro 7 fitur ini sudah stabil (pindah dari experimental.csp).
    csp: {
      directives: [
        "default-src 'self'",
        "connect-src 'self'",
        "img-src 'self' data:",
        "object-src 'none'",
        "base-uri 'self'",
        "form-action 'self'",
        "frame-ancestors 'none'",
      ],
      scriptDirective: { resources: ["'self'"] },
      // Komponen UI menulis style inline (posisi dialog/dropdown), jadi inline style diizinkan.
      styleDirective: { resources: ["'self'", "'unsafe-inline'"] },
    },
  },
  // Proyek ini tidak memakai Astro sessions (session dashboard disimpan di Postgres),
  // jadi nonaktifkan supaya adapter tidak auto-provision namespace KV "SESSION" saat deploy.
  session: false,
  server: { port: 4321, host: true },
});
