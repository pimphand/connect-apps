import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { customerTopupSchema } from '@/schemas/customer-money';
import { createCustomerTopUp } from '@/server/customer-topup.service';

export const prerender = false;

/**
 * Membuat satu niat top up beserta halaman pembayarannya.
 *
 * Niatnya berdiri sendiri, bukan saldo yang langsung bertambah: saldo hanya berubah ketika
 * gateway mengabarkan pembayarannya benar-benar diterima (lihat `/api/v1/webhooks/midtrans`).
 * Aplikasi menerima `payment_url`, membukanya di peramban, lalu memeriksa statusnya setelah
 * pengguna kembali.
 *
 * Pembatas laju dipasang bukan karena endpoint ini mahal di sisi kita, melainkan karena setiap
 * panggilan membuat tagihan nyata di penyedia pembayaran.
 */
export const POST: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  await enforceRateLimit({
    bucket: `customer:topup:${user.id}`,
    limit: 10,
    windowSeconds: 60,
  });

  const body = await readJsonBody(request);
  const input = parseWithSchema(customerTopupSchema, body);

  return ok(await createCustomerTopUp({ userId: user.id, amount: input.amount }), 201);
};
