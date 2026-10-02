import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { updateCustomerProfileSchema } from '@/schemas/auth';
import { getCustomerProfile, updateCustomerProfile } from '@/server/auth.service';

export const prerender = false;

export const GET: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  return ok(await getCustomerProfile(user.id));
};

/**
 * Mengubah nama & telepon penumpang dari layar Profil.
 *
 * Balasannya profil yang **sudah diperbarui** (bukan sekadar `{ ok: true }`) supaya aplikasi
 * tidak perlu permintaan kedua hanya untuk menampilkan hasilnya — dan agar yang tampil adalah
 * nilai yang benar-benar tersimpan, bukan yang diketik.
 */
export const PATCH: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const body = await readJsonBody(request);
  const input = parseWithSchema(updateCustomerProfileSchema, body);

  return ok(
    await updateCustomerProfile({ userId: user.id, name: input.name, phone: input.phone }),
  );
};
