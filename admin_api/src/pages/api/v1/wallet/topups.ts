import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { customerTopupListQuerySchema } from '@/schemas/customer-money';
import { listCustomerTopUps } from '@/server/customer-topup.service';

export const prerender = false;

/**
 * Riwayat isi saldo penumpang pemanggil, terbaru dulu (kursor sama seperti daftar lain).
 *
 * Inilah layar yang menjawab "isi saldo saya yang mana yang sudah masuk?": setiap baris
 * membawa nominal, status, dan waktunya. Hanya niat milik pengguna yang sedang masuk yang
 * dikembalikan — filternya `userId` dari token, bukan dari kueri.
 */
export const GET: APIRoute = async ({ request, url }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const input = parseWithSchema(customerTopupListQuerySchema, readSearchParams(url));

  const page = await listCustomerTopUps({
    userId: user.id,
    limit: input.limit,
    cursor: input.cursor,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
