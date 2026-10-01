import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { driverLedgerQuerySchema } from '@/schemas/driver-money';
import { listDriverWalletLedger } from '@/server/driver-topup.service';

export const prerender = false;

/**
 * Mutasi saldo driver, terbaru dulu (kursor sama seperti daftar lain).
 *
 * Inilah layar yang menjawab "kok saldo saya berubah?": setiap baris ledger menyimpan `reason`
 * dan `balance_after`, jadi angka di layar tidak pernah dihitung ulang di klien.
 */
export const GET: APIRoute = async ({ request, url }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const input = parseWithSchema(driverLedgerQuerySchema, readSearchParams(url));

  const page = await listDriverWalletLedger({
    driverId: driver.driverId,
    limit: input.limit,
    cursor: input.cursor,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
