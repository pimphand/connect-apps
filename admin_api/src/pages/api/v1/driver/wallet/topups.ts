import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { okList } from '@/lib/http/envelope';
import { parseWithSchema, readSearchParams } from '@/lib/http/validate';
import { driverTopupListQuerySchema } from '@/schemas/driver-money';
import { listDriverTopUps } from '@/server/driver-topup.service';

export const prerender = false;

/**
 * Riwayat top up driver pemanggil, terbaru dulu (kursor sama seperti daftar lain).
 *
 * Menjawab "top up saya yang mana yang sudah masuk?" — pertanyaan yang berbeda dari mutasi
 * saldo (`/api/v1/driver/wallet/ledger`), yang menjawab "kok saldo saya berubah?". Filter
 * `driverId` diambil dari token, jadi riwayat driver lain tidak pernah ikut.
 */
export const GET: APIRoute = async ({ request, url }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const input = parseWithSchema(driverTopupListQuerySchema, readSearchParams(url));

  const page = await listDriverTopUps({
    driverId: driver.driverId,
    limit: input.limit,
    cursor: input.cursor,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
