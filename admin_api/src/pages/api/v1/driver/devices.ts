import type { APIRoute } from 'astro';

import { requireDriverRequest } from '@/lib/auth/jwt';
import { ok } from '@/lib/http/envelope';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverDeviceRemovalSchema, driverDeviceSchema } from '@/schemas/drivers';
import { registerDriverDevice, removeDriverDevice } from '@/server/device.service';

export const prerender = false;

/**
 * Perangkat driver untuk notifikasi push (butir #3 fase 2).
 *
 * `POST` mendaftarkan/menyegarkan token Firebase; `DELETE` melupakannya saat driver keluar.
 * Endpoint ini sengaja hanya menyimpan token — **bukan** mengirim notifikasi. Pengirimannya
 * menempel di feed tawaran (`request-feed.service.ts`), tempat yang sudah tahu siapa saja yang
 * menerima event realtime, sehingga daftar penerima notifikasi tidak dihitung ulang dan tidak
 * bisa berbeda dari daftar penerima tawaran.
 *
 * Kalau kredensial FCM belum diisi di server, pendaftaran tetap berhasil dan tidak ada yang
 * dikirim: aplikasi tidak perlu tahu-menahu soal itu, dan fitur inti (kanal realtime) tetap
 * berjalan seperti sebelumnya.
 */
export const POST: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverDeviceSchema, body);

  await registerDriverDevice({
    driverId: driver.driverId,
    token: input.token,
    platform: input.platform,
  });

  return ok({ registered: true });
};

/** Melupakan perangkat saat driver keluar, supaya notifikasi tidak lagi dikirim ke ponsel itu. */
export const DELETE: APIRoute = async ({ request }) => {
  const driver = await requireDriverRequest(request);
  if (driver instanceof Response) return driver;

  const body = await readJsonBody(request);
  const input = parseWithSchema(driverDeviceRemovalSchema, body);

  await removeDriverDevice({ driverId: driver.driverId, token: input.token });

  return ok({ removed: true });
};
