import { randomUUID } from 'node:crypto';

import { and, count, eq, gte, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { loginAttempts, refreshTokens, staffUsers, users } from '@/db/schema';
import { AppError, businessError, conflict, unauthorized } from '@/lib/http/errors';
import { enforceRateLimit } from '@/lib/http/rate-limit';
import { hashPassword, verifyPassword } from '@/lib/auth/password';
import {
  createDashboardSession,
  revokeDashboardSession,
  revokeStaffSessions,
  type StaffPrincipal,
} from '@/lib/auth/session';
import {
  issueRefreshToken,
  resolveRefreshToken,
  revokeRefreshToken,
  signAccessToken,
} from '@/lib/auth/jwt';

import { recordAudit } from './audit.service';
import { getWalletBalance } from './payment.service';
import { toCustomerDTO, toStaffDTO, type CustomerRow, type StaffDTO } from './dto';

export const ACCESS_TOKEN_TTL_SECONDS = 15 * 60;

const LOCK_WINDOW_SECONDS = 15 * 60;
const MAX_FAILED_ATTEMPTS = 5;

export interface AuthSession {
  user: ReturnType<typeof toCustomerDTO>;
  access_token: string;
  refresh_token: string;
  expires_in: number;
}

async function recordLoginAttempt(email: string, ip: string, success: boolean): Promise<void> {
  await db
    .insert(loginAttempts)
    .values({ id: randomUUID(), email: email.toLowerCase(), ip, success });
}

async function recentFailures(email: string): Promise<number> {
  const since = new Date(Date.now() - LOCK_WINDOW_SECONDS * 1000);
  const [row] = await db
    .select({ total: count() })
    .from(loginAttempts)
    .where(
      and(
        eq(loginAttempts.email, email.toLowerCase()),
        eq(loginAttempts.success, false),
        gte(loginAttempts.createdAt, since),
      ),
    );

  return row?.total ?? 0;
}

async function assertAccountNotLocked(email: string): Promise<void> {
  const failures = await recentFailures(email);
  if (failures < MAX_FAILED_ATTEMPTS) return;

  throw new AppError('ACCOUNT_LOCKED', 429, 'Akun terkunci sementara setelah 5 kali gagal masuk.', {
    retry_after_seconds: LOCK_WINDOW_SECONDS,
  });
}

export interface RegisterCustomerInput {
  name: string;
  email: string;
  phone: string;
  password: string;
  ip: string;
  now?: Date;
}

export async function registerCustomer(input: RegisterCustomerInput): Promise<AuthSession> {
  await enforceRateLimit({ bucket: `auth:register:ip:${input.ip}`, limit: 10, windowSeconds: 60 });

  const email = input.email.trim().toLowerCase();
  const phone = input.phone.trim();

  const [emailTaken] = await db
    .select({ id: users.id })
    .from(users)
    .where(eq(users.email, email))
    .limit(1);
  if (emailTaken)
    throw conflict('EMAIL_TAKEN', 'Email ini sudah terdaftar. Masuk dengan email tersebut.');

  const [phoneTaken] = await db
    .select({ id: users.id })
    .from(users)
    .where(eq(users.phone, phone))
    .limit(1);
  if (phoneTaken) throw conflict('PHONE_TAKEN', 'Nomor telepon ini sudah terdaftar.');

  const passwordHash = await hashPassword(input.password);

  const [created] = await db
    .insert(users)
    .values({
      id: randomUUID(),
      name: input.name.trim(),
      email,
      phone,
      passwordHash,
      status: 'active',
    })
    .returning();

  if (!created)
    throw businessError('REGISTER_FAILED', 'Pendaftaran gagal. Coba lagi sebentar lagi.');

  return buildSession(created);
}

async function buildSession(user: CustomerRow): Promise<AuthSession> {
  const [accessToken, refreshToken] = await Promise.all([
    signAccessToken({ subjectId: user.id, role: 'customer' }),
    issueRefreshToken('customer', user.id),
  ]);

  const balance = await getWalletBalance(user.id);

  return {
    user: toCustomerDTO(user, balance),
    access_token: accessToken,
    refresh_token: refreshToken,
    expires_in: ACCESS_TOKEN_TTL_SECONDS,
  };
}

export async function loginCustomer(input: {
  email: string;
  password: string;
  ip: string;
}): Promise<AuthSession> {
  await enforceRateLimit({ bucket: `auth:login:ip:${input.ip}`, limit: 10, windowSeconds: 60 });
  await assertAccountNotLocked(input.email);

  const email = input.email.trim().toLowerCase();
  const [user] = await db.select().from(users).where(eq(users.email, email)).limit(1);

  const passwordMatches = user ? await verifyPassword(user.passwordHash, input.password) : false;
  if (!user || !passwordMatches || user.deletedAt) {
    await recordLoginAttempt(email, input.ip, false);
    throw new AppError('LOGIN_FAILED', 401, 'Email atau kata sandi tidak sesuai.');
  }

  if (user.status === 'blocked') {
    await recordLoginAttempt(email, input.ip, false);
    throw new AppError('ACCOUNT_BLOCKED', 403, 'Akun Anda diblokir. Hubungi dukungan Connect.');
  }

  await recordLoginAttempt(email, input.ip, true);

  return buildSession(user);
}

export async function refreshCustomerSession(refreshToken: string): Promise<{
  access_token: string;
  refresh_token: string;
  expires_in: number;
}> {
  const resolved = await resolveRefreshToken(refreshToken);
  if (!resolved || resolved.subjectType !== 'customer') {
    throw unauthorized('Sesi sudah berakhir. Silakan masuk kembali.');
  }

  const [user] = await db.select().from(users).where(eq(users.id, resolved.subjectId)).limit(1);
  if (!user || user.deletedAt || user.status === 'blocked') {
    throw unauthorized('Sesi sudah berakhir. Silakan masuk kembali.');
  }

  // Rotasi: token lama dicabut supaya refresh token tidak bisa dipakai dua kali.
  await revokeRefreshToken(refreshToken);
  const [accessToken, newRefreshToken] = await Promise.all([
    signAccessToken({ subjectId: user.id, role: 'customer' }),
    issueRefreshToken('customer', user.id),
  ]);

  return {
    access_token: accessToken,
    refresh_token: newRefreshToken,
    expires_in: ACCESS_TOKEN_TTL_SECONDS,
  };
}

export async function logoutCustomer(refreshToken: string | null): Promise<void> {
  if (refreshToken) await revokeRefreshToken(refreshToken);
}

export async function getCustomerProfile(userId: string) {
  const [user] = await db.select().from(users).where(eq(users.id, userId)).limit(1);
  if (!user) throw unauthorized();

  return toCustomerDTO(user, await getWalletBalance(userId));
}

export interface StaffLoginResult {
  staff: StaffDTO;
  token: string;
  expiresAt: Date;
}

export async function loginStaff(input: {
  email: string;
  password: string;
  ip: string;
  userAgent: string;
}): Promise<StaffLoginResult> {
  await enforceRateLimit({
    bucket: `auth:staff-login:ip:${input.ip}`,
    limit: 10,
    windowSeconds: 60,
  });
  await assertAccountNotLocked(input.email);

  const email = input.email.trim().toLowerCase();
  const [staff] = await db.select().from(staffUsers).where(eq(staffUsers.email, email)).limit(1);

  const passwordMatches = staff ? await verifyPassword(staff.passwordHash, input.password) : false;

  if (!staff || !passwordMatches) {
    await recordLoginAttempt(email, input.ip, false);
    await recordAudit({
      staffUserId: staff?.id ?? null,
      action: 'staff.login_failed',
      entityType: 'staff_user',
      entityId: staff?.id ?? null,
      ip: input.ip,
    });
    throw new AppError('LOGIN_FAILED', 401, 'Email atau kata sandi tidak sesuai.');
  }

  if (staff.status !== 'active') {
    await recordLoginAttempt(email, input.ip, false);
    throw new AppError('STAFF_INACTIVE', 403, 'Akun ini tidak bisa dipakai lagi. Hubungi admin.');
  }

  await recordLoginAttempt(email, input.ip, true);

  const session = await createDashboardSession(staff.id, {
    ip: input.ip,
    userAgent: input.userAgent,
  });
  await db
    .update(staffUsers)
    .set({ lastLoginAt: new Date(), updatedAt: new Date() })
    .where(eq(staffUsers.id, staff.id));

  await recordAudit({
    staffUserId: staff.id,
    action: 'staff.login',
    entityType: 'staff_user',
    entityId: staff.id,
    ip: input.ip,
  });

  return {
    staff: toStaffDTO({ ...staff, lastLoginAt: new Date() }),
    token: session.token,
    expiresAt: session.expiresAt,
  };
}

export async function logoutStaff(token: string): Promise<void> {
  await revokeDashboardSession(token);
}

export async function revokeSessionsAndDisable(staffUserId: string): Promise<void> {
  await revokeStaffSessions(staffUserId);
  await db
    .update(staffUsers)
    .set({ status: 'suspended', updatedAt: new Date() })
    .where(eq(staffUsers.id, staffUserId));
  await db
    .update(refreshTokens)
    .set({ revokedAt: new Date(), updatedAt: new Date() })
    .where(and(eq(refreshTokens.subjectId, staffUserId), sql`${refreshTokens.revokedAt} IS NULL`));
}

export type { StaffPrincipal };
