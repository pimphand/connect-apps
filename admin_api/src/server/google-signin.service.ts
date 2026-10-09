import { createRemoteJWKSet, jwtVerify } from 'jose';

import { env } from '@/env';
import { AppError } from '@/lib/http/errors';

/**
 * Verifikasi **ID token Google** untuk masuk ke aplikasi driver.
 *
 * Token dibuat di ponsel (`google_sign_in`) dan dibawa utuh ke sini; server tidak
 * pernah mempercayai klaim apa pun sebelum tanda tangannya diverifikasi terhadap JWKS
 * Google, lalu kebijakan di bawah diperiksa: `aud` harus salah satu OAuth Client ID
 * milik aplikasi ini, `iss` harus akun Google, `exp` masih berlaku, dan email akunnya
 * sudah diverifikasi Google.
 *
 * Tiga kegagalan dipisah supaya pesannya bisa ditindaklanjuti (§7.1 — klien bercabang
 * pada `code`, bukan `message`):
 *
 * * `GOOGLE_SIGNIN_UNAVAILABLE` (503) — `GOOGLE_CLIENT_IDS` belum diisi; fiturnya memang
 *   belum diaktifkan, bukan token yang salah.
 * * `GOOGLE_TOKEN_INVALID` (401) — token kadaluarsa, audience/issuer salah, atau
 *   tanda tangannya tidak sah.
 * * `GOOGLE_EMAIL_UNVERIFIED` (401) — email akun Google belum diverifikasi, jadi tidak
 *   layak jadi identitas akun driver.
 */

const GOOGLE_ISSUERS = new Set(['https://accounts.google.com', 'accounts.google.com']);

/**
 * Satu-satunya bentuk `aud` ID token Google: `<angka>-<random>.apps.googleusercontent.com`.
 *
 * Difiltrasi di sini karena nilai yang salah format lebih menyesatkan daripada berguna:
 * angka telanjang (mis. `client_id` milik **service account** Firebase yang serupa disalin
 * tanpa sadar) tidak akan pernah cocok dengan `aud`, sehingga semua login Google berakhir
 * `GOOGLE_TOKEN_INVALID`. Entri seperti itu dibuang supaya konfigurasi yang belum benar
 * terbaca sebagai "fitur belum dikonfigurasi" (`GOOGLE_SIGNIN_UNAVAILABLE`), bukan sebagai
 * token yang ditolak.
 */
const GOOGLE_CLIENT_ID_SUFFIX = '.apps.googleusercontent.com';

/** JWKS Google; di-cache per isolate karena kuncinya jarang berputar. */
const GOOGLE_JWKS_URL = 'https://www.googleapis.com/oauth2/v3/certs';

let googleJwks: ReturnType<typeof createRemoteJWKSet> | null = null;

/** Klaim mentah hasil verifikasi tanda tangan (bentuk JWT: `sub`, `aud`, `iss`, `exp`, …). */
export type GoogleTokenClaims = Record<string, unknown>;

/**
 * Verifikasi tanda tangan satu token. Sengaja dipisah dari pemeriksaan kebijakan di
 * bawah supaya unit test bisa memasok klaim sintetis tanpa menghasilkan JWT sungguhan.
 */
export type GoogleTokenVerifier = (idToken: string) => Promise<GoogleTokenClaims>;

export interface GoogleIdentity {
  /** `sub` akun Google — kunci penautan akun driver yang stabil (tidak berubah). */
  sub: string;
  /** Email akun (sudah diverifikasi Google saat sampai di sini). */
  email: string;
  /** Nama tampilan dari akun Google; `null` kalau Google tidak mengirimkannya. */
  name: string | null;
}

/** Daftar OAuth Client ID yang boleh memakai login Google, dari `GOOGLE_CLIENT_IDS`. */
export function googleClientIds(source: string | undefined = env.GOOGLE_CLIENT_IDS): string[] {
  return (source ?? '')
    .split(',')
    .map((value) => value.trim())
    .filter((value) => value.endsWith(GOOGLE_CLIENT_ID_SUFFIX));
}

const defaultVerifier: GoogleTokenVerifier = async (idToken) => {
  googleJwks ??= createRemoteJWKSet(new URL(GOOGLE_JWKS_URL));
  // Audience/issuer/expire sengaja **tidak** diberikan ke jose: ketiganya diperiksa di
  // bawah supaya kebijakannya terbaca di satu tempat dan bisa diuji tanpa JWT sungguhan.
  const { payload } = await jwtVerify(idToken, googleJwks, { clockTolerance: 30 });
  return payload as GoogleTokenClaims;
};

const invalidToken = (message: string): AppError =>
  new AppError('GOOGLE_TOKEN_INVALID', 401, message);

/**
 * Memverifikasi satu ID token Google menjadi identitas yang layak dipakai sebagai akun.
 *
 * @param options.clientIds — daftar audience yang diizinkan; kosong berarti fitur belum
 *   dikonfigurasi dan langsung ditolak (`GOOGLE_SIGNIN_UNAVAILABLE`).
 * @param options.verifier — pengganti verifikasi tanda tangan (uji).
 */
export async function verifyGoogleIdToken(
  idToken: string,
  options: { clientIds: string[]; verifier?: GoogleTokenVerifier },
): Promise<GoogleIdentity> {
  const { clientIds } = options;
  const verifier = options.verifier ?? defaultVerifier;

  if (clientIds.length === 0) {
    throw new AppError(
      'GOOGLE_SIGNIN_UNAVAILABLE',
      503,
      'Login Google belum diaktifkan di server. Masuk dengan nomor telepon.',
    );
  }

  const trimmed = idToken.trim();
  if (!trimmed) throw invalidToken('Sesi Google tidak valid. Coba lagi.');

  let claims: GoogleTokenClaims;
  try {
    claims = await verifier(trimmed);
  } catch {
    // Termasuk kegagalan jaringan ke JWKS: bagi pengguna hasilnya sama — token tidak
    // bisa dipercaya, jadi pesannya disatukan supaya tidak membocorkan detail internal.
    throw invalidToken('Sesi Google tidak valid. Coba lagi.');
  }

  const sub = typeof claims.sub === 'string' ? claims.sub.trim() : '';
  if (!sub) throw invalidToken('Sesi Google tidak valid. Coba lagi.');

  const audience = claims.aud;
  const allowed =
    typeof audience === 'string'
      ? clientIds.includes(audience)
      : Array.isArray(audience) &&
        audience.some((value) => typeof value === 'string' && clientIds.includes(value));
  if (!allowed) throw invalidToken('Sesi Google tidak cocok dengan aplikasi ini. Coba lagi.');

  const issuer = typeof claims.iss === 'string' ? claims.iss : '';
  if (!GOOGLE_ISSUERS.has(issuer)) throw invalidToken('Sesi Google tidak valid. Coba lagi.');

  const expiresAt = typeof claims.exp === 'number' ? claims.exp : 0;
  if (expiresAt <= Math.floor(Date.now() / 1000)) {
    throw invalidToken('Sesi Google kedaluarsa. Coba lagi.');
  }

  const email = typeof claims.email === 'string' ? claims.email.trim().toLowerCase() : '';
  if (!email) throw invalidToken('Akun Google tidak punya alamat email.');
  if (claims.email_verified !== true && claims.email_verified !== 'true') {
    throw new AppError(
      'GOOGLE_EMAIL_UNVERIFIED',
      401,
      'Email Google ini belum diverifikasi. Verifikasi dulu di akun Googlemu.',
    );
  }

  const name = typeof claims.name === 'string' && claims.name.trim() ? claims.name.trim() : null;

  return { sub, email, name };
}
