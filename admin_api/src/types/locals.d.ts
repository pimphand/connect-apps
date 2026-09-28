/// <reference types="astro/client" />

declare namespace App {
  interface Locals {
    requestId: string;
    staff: import('@/lib/auth/session').StaffPrincipal | null;
  }
}
