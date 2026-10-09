import type { APIRoute } from 'astro';

import { ok } from '@/lib/http/envelope';
import { getClientIp, getUserAgent } from '@/lib/http/request';
import { parseWithSchema, readJsonBody } from '@/lib/http/validate';
import { driverGoogleSigninSchema } from '@/schemas/auth';
import { signInDriverWithGoogle } from '@/server/auth.service';

export const prerender = false;

/**
 * Masuk/daftar lewat Google (`POST /api/v1/driver/auth/google`) — pola register-or-login.
 *
 * Klien mengirim `id_token` hasil `google_sign_in`; server memverifikasinya lalu memilih
 * jalurnya sendiri (lihat `signInDriverWithGoogle`):
 *
 * * akun Google sudah terdaftar → sesi keluar;
 * * belum, dan klien mengirim data kendaraan lengkap → baris driver `pending` dibuat + sesi;
 * * belum, dan data kendaraan tidak dikirim → `409 GOOGLE_PROFILE_REQUIRED`, yang klien
 *   jawabi dengan menampilkan formulir pendaftaran lalu mengulang permintaan ini.
 *
 * Tidak ada yang dipercaya dari klaim Google selain hasil verifikasi tanda tangan di
 * `src/server/google-signin.service.ts`.
 */
export const POST: APIRoute = async ({ request }) => {
  const body = await readJsonBody(request);
  const input = parseWithSchema(driverGoogleSigninSchema, body);

  // Skema sudah menjamin isinya "semua atau tidak sama sama sekali" (superRefine), jadi
  // pemeriksaan di badi hanya untuk memuaskan TypeScript — bukan aturan bisnis kedua.
  const profile =
    input.name !== undefined &&
    input.phone !== undefined &&
    input.vehicle_type !== undefined &&
    input.plate_number !== undefined
      ? {
          name: input.name,
          phone: input.phone,
          plateNumber: input.plate_number,
          vehicleType: input.vehicle_type,
        }
      : undefined;

  const session = await signInDriverWithGoogle({
    idToken: input.id_token,
    ip: getClientIp(request),
    userAgent: getUserAgent(request),
    device: input.device,
    profile,
  });

  return ok(session);
};
