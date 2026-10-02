import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { orderRatingSchema } from '@/schemas/orders';
import { hashRequest, withIdempotency } from '@/server/idempotency.service';
import { rateOrder, type RateOrderResult } from '@/server/rating.service';

export const prerender = false;

/**
 * Penumpang menilai driver setelah perjalanan selesai (`docs/phase3_rating.md`).
 *
 * `Idempotency-Key` **opsional** di sini: penjaga utama "sekali per order" adalah unique index
 * `order_ratings_order_idx`, jadi menekan tombol dua kali tetap berakhir `ORDER_ALREADY_RATED`,
 * bukan dua baris. Klien yang mengirim header tetap mendapat pemutaran ulang respons yang sama.
 */
export const POST: APIRoute = async ({ request, params }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const orderId = params.id ?? '';
  const body = await readJsonBody(request);
  const input = parseWithSchema(orderRatingSchema, body);

  const run = async (): Promise<{ data: RateOrderResult; status: number }> => ({
    data: await rateOrder({
      userId: user.id,
      orderId,
      stars: input.stars,
      comment: input.comment ?? null,
    }),
    status: 200,
  });

  const idempotencyKey = request.headers.get('Idempotency-Key');
  if (!idempotencyKey) {
    return ok((await run()).data);
  }

  const result = await withIdempotency<RateOrderResult>({
    key: idempotencyKey,
    endpoint: `POST /api/v1/orders/${orderId}/rating`,
    actorId: user.id,
    requestHash: hashRequest({ orderId, stars: input.stars, comment: input.comment ?? null }),
    run,
  });

  return ok(result.data);
};
