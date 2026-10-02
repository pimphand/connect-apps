import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { customerLedgerQuerySchema } from '@/schemas/customer-money';
import { listWalletLedger } from '@/server/payment.service';

export const prerender = false;

/**
 * Mutasi saldo penumpang, terbaru dulu (kursor sama seperti daftar lain).
 *
 * Berbeda dari `/api/v1/wallet/topups` yang hanya berisi niat isi saldo: di sini yang dibaca
 * adalah ledger dompetnya sendiri — setiap perubahan saldo beserta `reason` dan
 * `balance_after`-nya. Angka di layar tidak pernah dihitung ulang di klien; yang tercatat di
 * ledger itulah yang ditampilkan. Filter `userId` diambil dari token, bukan dari kueri, jadi
 * mutasi penumpang lain tidak pernah bisa terbaca.
 */
export const GET: APIRoute = async ({ request, url }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const input = parseWithSchema(customerLedgerQuerySchema, readSearchParams(url));

  const page = await listWalletLedger({
    userId: user.id,
    limit: input.limit,
    cursor: input.cursor,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
