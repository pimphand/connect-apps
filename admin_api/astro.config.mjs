// @ts-check
import { defineConfig } from 'astro/config';
import vue from '@astrojs/vue';
import tailwindcss from '@tailwindcss/vite';
import node from '@astrojs/node';

export default defineConfig({
  output: 'server',
  adapter: node({ mode: 'standalone' }),
  integrations: [vue()],
  // cast: bun menaruh dua copy fisik vite (astro nested) — tipenya identik tapi path berbeda, jadi TS menganggapnya type berbeda.
  vite: { plugins: [/** @type {any} */ (tailwindcss())] },
  security: { checkOrigin: true }, // proteksi CSRF untuk request on-demand
  experimental: {
    // CSP hanya origin sendiri; Astro menambahkan hash untuk script/style-nya sendiri.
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
  server: { port: 4321, host: true },
});
