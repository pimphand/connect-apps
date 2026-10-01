import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { getClientIp } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { registerDriverSchema } from '@/schemas/auth';
import { registerDriver } from '@/server/auth.service';

export const prerender = false;

/**
 * Pendaftaran driver dari aplikasi — menghasilkan sesi realm `connect-driver` (201).
 *
 * Akunnya berstatus `pending` sampai dokumennya diverifikasi admin, tetapi sesinya langsung
 * diberikan supaya aplikasi bisa membawa driver ke langkah berikutnya (unggah KTP/SIM/STNK)
 * tanpa memintanya masuk lagi. Karena itu endpoint ini mengembalikan bentuk yang sama persis
 * dengan `POST /api/v1/driver/auth/login`.
 */
export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(registerDriverSchema, body);

  const session = await registerDriver({
    name: input.name,
    phone: input.phone,
    password: input.password,
    vehicleType: input.vehicle_type,
    plateNumber: input.plate_number,
    ip: getClientIp(request),
  });

  return ok(session, 201);
};
