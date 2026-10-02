import type { APIRoute } from 'astro';

import { requireCustomer } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { deviceRegistrationSchema, deviceRemovalSchema } from '@/schemas/devices';
import { registerCustomerDevice, removeCustomerDevice } from '@/server/device.service';

export const prerender = false;

/**
 * Perangkat penumpang untuk notifikasi push.
 *
 * `POST` mendaftarkan/menyegarkan token Firebase; `DELETE` melupakannya saat penumpang keluar.
 * Endpoint ini hanya menyimpan token — **bukan** mengirim notifikasi. Pengirimannya menempel di
 * penyelesaian top up (`customer-topup.service.ts`): tempat yang sudah tahu saldo benar-benar
 * bertambah, jadi daftar penerima tidak dihitung ulang dan tidak bisa berbeda dari daftar
 * orang yang benar-benar menerima uang.
 *
 * Kalau kredensial FCM belum diisi di server, pendaftaran tetap berhasil dan tidak ada yang
 * dikirim: aplikasi tidak perlu tahu-menahu soal itu.
 */
export const POST: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const body = await readJsonBody(request);
  const input = parseWithSchema(deviceRegistrationSchema, body);

  await registerCustomerDevice({
    userId: user.id,
    token: input.token,
    platform: input.platform,
  });

  return ok({ registered: true });
};

/** Melupakan perangkat saat penumpang keluar, supaya notifikasi tidak lagi dikirim ke ponsel itu. */
export const DELETE: APIRoute = async ({ request }) => {
  const user = await requireCustomer(request);
  if (user instanceof Response) return user;

  const body = await readJsonBody(request);
  const input = parseWithSchema(deviceRemovalSchema, body);

  await removeCustomerDevice({ userId: user.id, token: input.token });

  return ok({ removed: true });
};
