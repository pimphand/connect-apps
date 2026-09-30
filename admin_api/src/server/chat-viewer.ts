import { requirePrincipal } from '@/lib/auth/jwt';

import type { ChatViewer } from './chat.service';

/**
 * Sudut pandang pemanggil dari bearer token yang dibawanya.
 *
 * Aplikasi penumpang dan aplikasi driver memakai realm token yang berbeda, dan justru
 * `role` dari klaim itulah yang menentukan apakah sebuah pesan dibaca sebagai "pesan saya"
 * atau "pesan lawan bicara". Pemetaan ini dulu ditulis di dalam `messages.ts`; sekarang
 * dipakai bersama oleh endpoint chat dan endpoint gambar, karena dua tempat yang menebak
 * realm dengan cara masing-masing adalah cara paling mudah membocorkan percakapan orang lain.
 *
 * Mengembalikan `Response` (401) kalau tokennya tidak sah — pemanggil cukup meneruskannya,
 * pola yang sama dengan `requirePrincipal`.
 */
export async function chatViewerFrom(request: Request): Promise<ChatViewer | Response> {
  const principal = await requirePrincipal(request);
  if (principal instanceof Response) return principal;

  return principal.kind === 'customer'
    ? { role: 'customer', id: principal.customer.id }
    : { role: 'driver', id: principal.driverId };
}
