import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { distanceMeters } from '@/lib/geo';
import { fareEstimateSchema } from '@/schemas/orders';
import { estimateFare } from '@/server/fare.service';
import { validateVoucherForUser } from '@/server/voucher.service';

export const prerender = false;

export const POST: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  await enforceRateLimit({ bucket: `fare:estimate:${user.id}`, limit: 120, windowSeconds: 60 });

  const body = await readJsonBody(request);
  const input = parseWithSchema(fareEstimateSchema, body);
  const distance = distanceMeters(input.pickup, input.drop);

  const base = await estimateFare({
    serviceType: input.service_type,
    distanceMeters: distance,
    discount: 0,
  });

  const voucher = input.voucher_code
    ? await validateVoucherForUser({
        code: input.voucher_code,
        userId: user.id,
        fare: base.total,
      })
    : null;

  const estimate = voucher
    ? await estimateFare({
        serviceType: input.service_type,
        distanceMeters: distance,
        discount: voucher.discount,
      })
    : base;

  return ok({
    ...estimate,
    voucher_code: voucher?.code ?? null,
  });
};
