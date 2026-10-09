import { describe, expect, it } from 'vitest';

import { driverGoogleSigninSchema } from '@/schemas/auth';
import {
  googleClientIds,
  verifyGoogleIdToken,
  type GoogleTokenClaims,
  type GoogleTokenVerifier,
} from '@/server/google-signin.service';

const CLIENT_IDS = ['123-web.apps.googleusercontent.com'];

const baseClaims: GoogleTokenClaims = {
  sub: 'google-sub-123',
  aud: '123-web.apps.googleusercontent.com',
  iss: 'https://accounts.google.com',
  exp: Math.floor(Date.now() / 1000) + 300,
  email: 'Budi.Santoso@Gmail.com',
  email_verified: true,
  name: 'Budi Santoso',
};

/** Verifier palsu: mengembalikan klaim yang sudah ditata uji, tanpa jaringan maupun JWT. */
const verifierWith = (claims: GoogleTokenClaims): GoogleTokenVerifier => async () => claims;

/** Salinan klaim tanpa kunci tertentu (untuk menguji klaim yang hilang). */
const withoutClaims = (source: GoogleTokenClaims, ...keys: string[]): GoogleTokenClaims => {
  const copy: GoogleTokenClaims = { ...source };
  for (const key of keys) delete copy[key];
  return copy;
};

const rejectsWithCode = async (
  claims: GoogleTokenClaims | Error,
  code: string,
): Promise<void> => {
  const verifier: GoogleTokenVerifier = async () => {
    if (claims instanceof Error) throw claims;
    return claims;
  };

  await expect(
    verifyGoogleIdToken('token-untuk-uji-yang-cukup-panjang', { clientIds: CLIENT_IDS, verifier }),
  ).rejects.toMatchObject({ code });
};

describe('daftar client id Google', () => {
  it('memisahkan nilai berganda dan membuang spasi/kosong', () => {
    expect(googleClientIds('a.apps.googleusercontent.com , b.apps.googleusercontent.com,')).toEqual([
      'a.apps.googleusercontent.com',
      'b.apps.googleusercontent.com',
    ]);
  });

  it('kosong = tidak ada client id sama sekali', () => {
    expect(googleClientIds(undefined)).toEqual([]);
    expect(googleClientIds('')).toEqual([]);
  });

  it('membuang entri yang bukan client ID Google (mis. angka milik service account)', () => {
    // `100549082336488413280` adalah `client_id` service account Firebase — angka telanjang
    // yang tidak akan pernah cocok dengan `aud` token. Kalau lolos, semua login Google jadi
    // `GOOGLE_TOKEN_INVALID`; dengan difilter, konfigurasi itu terbaca sebagai "belum diisi".
    expect(googleClientIds('100549082336488413280')).toEqual([]);
    expect(
      googleClientIds(
        '100549082336488413280, 223726719179-abc123.apps.googleusercontent.com',
      ),
    ).toEqual(['223726719179-abc123.apps.googleusercontent.com']);
  });
});

describe('verifikasi ID token Google', () => {
  it('menghasilkan identitas dari klaim yang sah', async () => {
    const identity = await verifyGoogleIdToken('token-untuk-uji-yang-cukup-panjang', {
      clientIds: CLIENT_IDS,
      verifier: verifierWith(baseClaims),
    });

    expect(identity).toEqual({
      sub: 'google-sub-123',
      email: 'budi.santoso@gmail.com',
      name: 'Budi Santoso',
    });
  });

  it('menolak semua saat GOOGLE_CLIENT_IDS belum diisi', async () => {
    await expect(
      verifyGoogleIdToken('token-untuk-uji-yang-cukup-panjang', {
        clientIds: [],
        verifier: verifierWith(baseClaims),
      }),
    ).rejects.toMatchObject({ code: 'GOOGLE_SIGNIN_UNAVAILABLE', status: 503 });
  });

  it('menolak audience yang bukan milik aplikasi ini', async () => {
    await rejectsWithCode({ ...baseClaims, aud: 'klien-lain.apps.googleusercontent.com' }, 'GOOGLE_TOKEN_INVALID');
  });

  it('menerima audience berbentuk daftar selama satu anggotanya diizinkan', async () => {
    const identity = await verifyGoogleIdToken('token-untuk-uji-yang-cukup-panjang', {
      clientIds: CLIENT_IDS,
      verifier: verifierWith({ ...baseClaims, aud: ['klien-lain', CLIENT_IDS[0] as string] }),
    });

    expect(identity.sub).toBe('google-sub-123');
  });

  it('menolak issuer yang bukan akun Google', async () => {
    await rejectsWithCode({ ...baseClaims, iss: 'https://malicious.example' }, 'GOOGLE_TOKEN_INVALID');
  });

  it('menolak token yang sudah kedaluwarsa', async () => {
    await rejectsWithCode(
      { ...baseClaims, exp: Math.floor(Date.now() / 1000) - 60 },
      'GOOGLE_TOKEN_INVALID',
    );
  });

  it('menolak token tanpa sub maupun tanpa email', async () => {
    await rejectsWithCode(withoutClaims(baseClaims, 'sub'), 'GOOGLE_TOKEN_INVALID');
    await rejectsWithCode(withoutClaims(baseClaims, 'email'), 'GOOGLE_TOKEN_INVALID');
  });

  it('menolak email Google yang belum diverifikasi', async () => {
    await rejectsWithCode({ ...baseClaims, email_verified: false }, 'GOOGLE_EMAIL_UNVERIFIED');
    await rejectsWithCode({ ...baseClaims, email_verified: 'no' }, 'GOOGLE_EMAIL_UNVERIFIED');
  });

  it('menerima `email_verified` berbentuk teks (bentuk tokeninfo Google)', async () => {
    const identity = await verifyGoogleIdToken('token-untuk-uji-yang-cukup-panjang', {
      clientIds: CLIENT_IDS,
      verifier: verifierWith({ ...baseClaims, email_verified: 'true' }),
    });

    expect(identity.email).toBe('budi.santoso@gmail.com');
  });

  it('menerjemahkan kegagalan verifikasi tanda tangan menjadi galat yang sama', async () => {
    await rejectsWithCode(new Error('signature mismatch'), 'GOOGLE_TOKEN_INVALID');
  });

  it('menolak token kosong sebelum menyentuh jaringan', async () => {
    await expect(
      verifyGoogleIdToken('   ', { clientIds: CLIENT_IDS, verifier: verifierWith(baseClaims) }),
    ).rejects.toMatchObject({ code: 'GOOGLE_TOKEN_INVALID' });
  });
});

describe('skema masuk/daftar lewat Google', () => {
  it('hanya butuh id_token untuk masuk ke akun yang sudah ada', () => {
    const parsed = driverGoogleSigninSchema.parse({ id_token: 'x'.repeat(40) });

    expect(parsed.id_token).toBe('x'.repeat(40));
    expect(parsed.name).toBeUndefined();
    expect(parsed.phone).toBeUndefined();
    expect(parsed.vehicle_type).toBeUndefined();
    expect(parsed.plate_number).toBeUndefined();
  });

  it('menerima data kendaraan lengkap untuk pendaftaran pertama', () => {
    const parsed = driverGoogleSigninSchema.parse({
      id_token: 'x'.repeat(40),
      name: 'Budi Santoso',
      phone: '+6281298765401',
      vehicle_type: 'car',
      plate_number: 'd 1234 abc',
    });

    expect(parsed.phone).toBe('+6281298765401');
    // Plat dinormalisasi sama seperti pendaftaran biasa: spasi hilang, huruf besar.
    expect(parsed.plate_number).toBe('D1234ABC');
  });

  it('menolak data kendaraan setengah-setengah', () => {
    const result = driverGoogleSigninSchema.safeParse({
      id_token: 'x'.repeat(40),
      phone: '081298765401',
    });

    expect(result.success).toBe(false);
  });

  it('menolak id_token yang terlalu pendek dan nomor telepon bukan Indonesia', () => {
    expect(driverGoogleSigninSchema.safeParse({ id_token: 'pendek' }).success).toBe(false);
    expect(
      driverGoogleSigninSchema.safeParse({ id_token: 'x'.repeat(40), phone: '12345' }).success,
    ).toBe(false);
  });
});
