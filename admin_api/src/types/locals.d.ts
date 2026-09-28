/// <reference types="astro/client" />

declare namespace App {
  interface Locals {
    requestId: string;
    staff: import('@/lib/auth/session').StaffPrincipal | null;
    // Catatan: `locals.runtime` (env/cf/caches) dihapus di Astro 6.
    // Binding Cloudflare diambil dari `import { env } from 'cloudflare:workers'`.
  }
}
