import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok, okList, fail } from '@/lib/http/envelope';
import { AppError } from '@/lib/http/errors';
import { parseWithSchema, readJsonBody, readSearchParams } from '@/lib/http/validate';
import { createOrderSchema, orderListQuerySchema } from '@/schemas/orders';
import { createOrder, listOrders } from '@/server/order.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const idempotencyKey = request.headers.get('Idempotency-Key');
  if (!idempotencyKey) {
    return fail(new AppError('IDEMPOTENCY_KEY_REQUIRED', 400, 'Header Idempotency-Key wajib dikirim.'));
  }

  const body = await readJsonBody(request);
  const input = parseWithSchema(createOrderSchema, body);

  const order = await createOrder({
    userId: user.id,
    idempotencyKey,
    input: {
      serviceType: input.service_type,
      pickup: input.pickup,
      drop: input.drop,
      paymentMethod: input.payment_method,
      voucherCode: input.voucher_code,
    },
  });

  return ok(order, 201);
};

export const GET: APIRoute = async ({ request, url }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const input = parseWithSchema(orderListQuerySchema, readSearchParams(url));
  const page = await listOrders({
    scopeCustomerId: user.id,
    status: input.status,
    cursor: input.cursor,
    limit: input.limit,
  });

  return okList(page.items, { has_more: page.hasMore, next_cursor: page.nextCursor });
};
