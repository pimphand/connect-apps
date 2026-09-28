import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { AppError } from '@/lib/http/errors';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { cancelOrderSchema } from '@/schemas/orders';
import { hashRequest, withIdempotency } from '@/server/idempotency.service';
import { cancelOrderByCustomer } from '@/server/order.service';
import type { OrderDetailDTO } from '@/server/dto';

export const prerender = false;

export const POST: APIRoute = async ({ request, params }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const orderId = params.id ?? '';
  const idempotencyKey = request.headers.get('Idempotency-Key');
  if (!idempotencyKey) {
    throw new AppError('IDEMPOTENCY_KEY_REQUIRED', 400, 'Header Idempotency-Key wajib dikirim.');
  }

  const body = await readJsonBody(request);
  const input = parseWithSchema(cancelOrderSchema, body);

  const result = await withIdempotency<OrderDetailDTO>({
    key: idempotencyKey,
    endpoint: `POST /api/v1/orders/${orderId}/cancel`,
    actorId: user.id,
    requestHash: hashRequest({ orderId, reason: input.reason }),
    run: async () => ({
      data: await cancelOrderByCustomer({ userId: user.id, orderId, reason: input.reason }),
      status: 200,
    }),
  });

  return ok(result.data);
};
