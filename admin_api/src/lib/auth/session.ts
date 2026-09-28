import { createHash, randomBytes } from 'node:crypto';

import { and, eq, gt, isNull } from 'drizzle-orm';

import { db } from '@/db/client';
import { dashboardSessions, staffUsers } from '@/db/schema';
import { env } from '@/env';
import type { StaffRole } from './rbac';

const SESSION_TTL_MS = env.SESSION_TTL_HOURS * 60 * 60 * 1000;
const SLIDING_THRESHOLD_MS = SESSION_TTL_MS * 0.25;

export interface StaffPrincipal {
  id: string;
  name: string;
  email: string;
  role: StaffRole;
  status: 'active' | 'suspended';
}

function hashToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

export async function createDashboardSession(
  staffUserId: string,
  meta: { ip: string; userAgent: string },
): Promise<{ token: string; expiresAt: Date }> {
  const token = randomBytes(32).toString('base64url');
  const expiresAt = new Date(Date.now() + SESSION_TTL_MS);

  await db.insert(dashboardSessions).values({
    staffUserId,
    tokenHash: hashToken(token),
    ip: meta.ip,
    userAgent: meta.userAgent,
    expiresAt,
  });

  return { token, expiresAt };
}

export async function resolveDashboardSession(token: string): Promise<StaffPrincipal | null> {
  const tokenHash = hashToken(token);

  const [row] = await db
    .select({
      sessionId: dashboardSessions.id,
      expiresAt: dashboardSessions.expiresAt,
      id: staffUsers.id,
      name: staffUsers.name,
      email: staffUsers.email,
      role: staffUsers.role,
      status: staffUsers.status,
    })
    .from(dashboardSessions)
    .innerJoin(staffUsers, eq(staffUsers.id, dashboardSessions.staffUserId))
    .where(
      and(
        eq(dashboardSessions.tokenHash, tokenHash),
        isNull(dashboardSessions.revokedAt),
        gt(dashboardSessions.expiresAt, new Date()),
      ),
    )
    .limit(1);

  if (!row) return null;

  // Sliding expiration: perpanjang hanya kalau sisa umur < 25%, bukan tiap request.
  if (row.expiresAt.getTime() - Date.now() < SLIDING_THRESHOLD_MS) {
    await db
      .update(dashboardSessions)
      .set({ expiresAt: new Date(Date.now() + SESSION_TTL_MS), updatedAt: new Date() })
      .where(eq(dashboardSessions.id, row.sessionId));
  }

  return {
    id: row.id,
    name: row.name,
    email: row.email,
    role: row.role,
    status: row.status,
  };
}

export async function revokeDashboardSession(token: string): Promise<void> {
  await db
    .update(dashboardSessions)
    .set({ revokedAt: new Date(), updatedAt: new Date() })
    .where(and(eq(dashboardSessions.tokenHash, hashToken(token)), isNull(dashboardSessions.revokedAt)));
}

/** Dipakai saat password/role staff berubah: semua sesi lama harus mati. */
export async function revokeStaffSessions(staffUserId: string): Promise<void> {
  await db
    .update(dashboardSessions)
    .set({ revokedAt: new Date(), updatedAt: new Date() })
    .where(and(eq(dashboardSessions.staffUserId, staffUserId), isNull(dashboardSessions.revokedAt)));
}

export interface SessionCookieOptions {
  name: string;
  value: string;
  httpOnly: true;
  secure: boolean;
  sameSite: 'lax';
  path: string;
  domain?: string;
  expires: Date;
  maxAge: number;
}

export function sessionCookie(token: string, expiresAt: Date): SessionCookieOptions {
  return {
    name: env.SESSION_COOKIE_NAME,
    value: token,
    httpOnly: true,
    secure: env.NODE_ENV === 'production',
    sameSite: 'lax',
    path: '/',
    ...(env.COOKIE_DOMAIN ? { domain: env.COOKIE_DOMAIN } : {}),
    expires: expiresAt,
    maxAge: Math.floor((expiresAt.getTime() - Date.now()) / 1000),
  };
}

export function clearedSessionCookie(): SessionCookieOptions {
  return {
    ...sessionCookie('', new Date(0)),
    maxAge: 0,
  };
}

export function sessionCookieName(): string {
  return env.SESSION_COOKIE_NAME;
}
