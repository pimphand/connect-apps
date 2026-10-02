import { createHash, randomBytes } from 'node:crypto';

import { and, eq, gt, isNull } from 'drizzle-orm';
import { SignJWT, decodeJwt, jwtVerify } from 'jose';

import { db } from '@/db/client';
import { refreshTokens, users } from '@/db/schema';
import { env } from '@/env';
import { forbidden, unauthorized } from '@/lib/http/errors';

export const CUSTOMER_AUDIENCE = 'connect-mobile';
export const DRIVER_AUDIENCE = 'connect-driver';
const ACCESS_TOKEN_TTL_SECONDS = 15 * 60;
const REFRESH_TOKEN_TTL_MS = 30 * 24 * 60 * 60 * 1000;

const secretKey = new TextEncoder().encode(env.JWT_SECRET);

export interface AccessTokenClaims {
  sub: string;
  role: 'customer' | 'driver';
  aud: string;
}

function hashToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

export async function signAccessToken(claims: {
  subjectId: string;
  role: 'customer' | 'driver';
}): Promise<string> {
  const audience = claims.role === 'customer' ? CUSTOMER_AUDIENCE : DRIVER_AUDIENCE;

  return new SignJWT({ role: claims.role })
    .setProtectedHeader({ alg: 'HS256' })
    .setSubject(claims.subjectId)
    .setIssuer(env.JWT_ISSUER)
    .setAudience(audience)
    .setIssuedAt()
    .setExpirationTime(`${ACCESS_TOKEN_TTL_SECONDS}s`)
    .sign(secretKey);
}

export async function verifyAccessToken(
  token: string,
  audience: string,
): Promise<AccessTokenClaims | null> {
  try {
    const { payload } = await jwtVerify(token, secretKey, {
      issuer: env.JWT_ISSUER,
      audience,
    });

    const role = payload.role;
    if ((role !== 'customer' && role !== 'driver') || !payload.sub) return null;

    return { sub: payload.sub, role, aud: audience };
  } catch {
    // Token lintas realm atau kedaluwarsa diperlakukan sama: tidak terautentikasi.
    return null;
  }
}

export async function issueRefreshToken(
  subjectType: 'customer' | 'driver',
  subjectId: string,
): Promise<string> {
  const token = randomBytes(32).toString('base64url');

  await db.insert(refreshTokens).values({
    subjectType,
    subjectId,
    tokenHash: hashToken(token),
    expiresAt: new Date(Date.now() + REFRESH_TOKEN_TTL_MS),
  });

  return token;
}

export async function resolveRefreshToken(
  token: string,
): Promise<{ subjectType: 'customer' | 'driver'; subjectId: string } | null> {
  const [row] = await db
    .select({
      subjectType: refreshTokens.subjectType,
      subjectId: refreshTokens.subjectId,
      id: refreshTokens.id,
    })
    .from(refreshTokens)
    .where(
      and(
        eq(refreshTokens.tokenHash, hashToken(token)),
        isNull(refreshTokens.revokedAt),
        gt(refreshTokens.expiresAt, new Date()),
      ),
    )
    .limit(1);

  return row ? { subjectType: row.subjectType, subjectId: row.subjectId } : null;
}

export async function revokeRefreshToken(token: string): Promise<void> {
  await db
    .update(refreshTokens)
    .set({ revokedAt: new Date(), updatedAt: new Date() })
    .where(eq(refreshTokens.tokenHash, hashToken(token)));
}

/**
 * Mencabut **semua** refresh token milik satu subjek (penumpang/driver).
 *
 * Dipakai saat login baru: sesi lama tidak boleh lagi bisa menukar refresh tokennya,
 * sehingga satu akun hanya punya satu sesi hidup. `subjectType` wajib ikut disaring
 * karena id penumpang dan driver ada di dua tabel terpisah.
 */
export async function revokeAllRefreshTokens(
  subjectType: 'customer' | 'driver',
  subjectId: string,
): Promise<void> {
  await db
    .update(refreshTokens)
    .set({ revokedAt: new Date(), updatedAt: new Date() })
    .where(
      and(
        eq(refreshTokens.subjectType, subjectType),
        eq(refreshTokens.subjectId, subjectId),
        isNull(refreshTokens.revokedAt),
      ),
    );
}

export interface CustomerPrincipal {
  id: string;
  name: string;
  email: string;
  phone: string;
}

function bearerToken(request: Request): string | null {
  const header = request.headers.get('authorization');
  if (!header?.toLowerCase().startsWith('bearer ')) return null;

  const token = header.slice(7).trim();
  return token.length > 0 ? token : null;
}

/** Mengembalikan principal atau Response 401 siap kirim. */
export async function requireCustomer(request: Request): Promise<CustomerPrincipal | Response> {
  const token = bearerToken(request);
  if (!token) return unauthorizedResponse();

  const claims = await verifyAccessToken(token, CUSTOMER_AUDIENCE);
  if (!claims || claims.role !== 'customer') return unauthorizedResponse();

  const [user] = await db
    .select({
      id: users.id,
      name: users.name,
      email: users.email,
      phone: users.phone,
      status: users.status,
      deletedAt: users.deletedAt,
    })
    .from(users)
    .where(eq(users.id, claims.sub))
    .limit(1);

  if (!user || user.deletedAt) return unauthorizedResponse();
  if (user.status === 'blocked') {
    return errorResponse(forbidden('Akun Anda diblokir. Hubungi dukungan Connect.'));
  }

  return { id: user.id, name: user.name, email: user.email, phone: user.phone };
}

export async function requireDriverRequest(
  request: Request,
): Promise<{ driverId: string; userId: string | null } | Response> {
  const token = bearerToken(request);
  if (!token) return unauthorizedResponse();

  const claims = await verifyAccessToken(token, DRIVER_AUDIENCE);
  if (!claims || claims.role !== 'driver') return unauthorizedResponse();

  return { driverId: claims.sub, userId: null };
}

/**
 * Principal gabungan untuk endpoint yang dipakai kedua aplikasi (mis. rute order).
 * Realm dibaca dari klaim `role` hanya untuk memilih audience mana yang diverifikasi —
 * token tetap wajib lolos verifikasi tanda tangan & issuer.
 */
export type Principal =
  | { kind: 'customer'; customer: CustomerPrincipal }
  | { kind: 'driver'; driverId: string };

export async function requirePrincipal(request: Request): Promise<Principal | Response> {
  const token = bearerToken(request);
  if (!token) return unauthorizedResponse();

  let role: unknown;
  try {
    role = decodeJwt(token).role;
  } catch {
    return unauthorizedResponse();
  }

  if (role === 'driver') {
    const driver = await requireDriverRequest(request);
    return driver instanceof Response ? driver : { kind: 'driver', driverId: driver.driverId };
  }

  const customer = await requireCustomer(request);
  return customer instanceof Response ? customer : { kind: 'customer', customer };
}

function unauthorizedResponse(): Response {
  return errorResponse(unauthorized());
}

function errorResponse(error: { code: string; status: number; message: string }): Response {
  return new Response(
    JSON.stringify({
      error: { code: error.code, message: error.message, details: {} },
      meta: { request_id: 'req_unauthenticated' },
    }),
    { status: error.status, headers: { 'Content-Type': 'application/json; charset=utf-8' } },
  );
}
