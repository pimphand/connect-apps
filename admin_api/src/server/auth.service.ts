import { randomUUID } from 'node:crypto';

import { and, count, eq, gte, inArray, ne, sql } from 'drizzle-orm';

import { db } from '@/db/client';
import { drivers, loginAttempts, refreshTokens, staffUsers, users } from '@/db/schema';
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
  revokeAllRefreshTokens,
  revokeRefreshToken,
  signAccessToken,
} from '@/lib/auth/jwt';

import { recordAudit } from './audit.service';
import { getWalletBalance } from './payment.service';
import { googleClientIds, verifyGoogleIdToken } from './google-signin.service';
import {
  toCustomerDTO,
  toDriverDTO,
  toStaffDTO,
  type CustomerRow,
  type DriverDTO,
  type DriverRow,
  type StaffDTO,
} from './dto';

export const ACCESS_TOKEN_TTL_SECONDS = 15 * 60;

const LOCK_WINDOW_SECONDS = 15 * 60;
const MAX_FAILED_ATTEMPTS = 5;

export interface AuthSession {
  user: ReturnType<typeof toCustomerDTO>;
  access_token: string;
  refresh_token: string;
  expires_in: number;
}

export interface DriverSession {
  driver: DriverDTO;
  access_token: string;
  refresh_token: string;
  expires_in: number;
}

/**
 * Metadata perangkat yang menemani satu percobaan login. Semua opsional — barisnya tetap
 * dicatat walau klien tidak mengirim apa pun (mis. permintaan dari luar aplikasi).
 */
export interface LoginDevice {
  platform?: string | undefined;
  brand?: string | undefined;
  model?: string | undefined;
  os_name?: string | undefined;
  os_version?: string | undefined;
  app_version?: string | undefined;
  cpu_cores?: number | undefined;
}

/**
 * `login_attempts.email` dipakai sebagai identifier umum: email untuk penumpang,
 * nomor telepon untuk driver.
 *
 * Metadata perangkat disimpan apa adanya untuk audit "siapa masuk dari mana". `ip` datang
 * dari header (tidak bisa dipalsukan klien lewat body), `user_agent` diambil dari request.
 */
async function recordLoginAttempt(
  email: string,
  ip: string,
  success: boolean,
  meta: { userAgent?: string | undefined; device?: LoginDevice | undefined } = {},
): Promise<void> {
  const device = meta.device ?? {};

  await db.insert(loginAttempts).values({
    id: randomUUID(),
    email: email.toLowerCase(),
    ip,
    success,
    userAgent: meta.userAgent?.slice(0, 250) ?? null,
    platform: device.platform ?? null,
    deviceBrand: device.brand ?? null,
    deviceModel: device.model ?? null,
    osName: device.os_name ?? null,
    osVersion: device.os_version ?? null,
    appVersion: device.app_version ?? null,
    cpuCores: device.cpu_cores ?? null,
  });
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
  userAgent?: string | undefined;
  device?: LoginDevice | undefined;
}): Promise<AuthSession> {
  await enforceRateLimit({ bucket: `auth:login:ip:${input.ip}`, limit: 10, windowSeconds: 60 });
  await assertAccountNotLocked(input.email);

  const email = input.email.trim().toLowerCase();
  const [user] = await db.select().from(users).where(eq(users.email, email)).limit(1);

  const meta = { userAgent: input.userAgent, device: input.device };
  const passwordMatches = user ? await verifyPassword(user.passwordHash, input.password) : false;
  if (!user || !passwordMatches || user.deletedAt) {
    await recordLoginAttempt(email, input.ip, false, meta);
    throw new AppError('LOGIN_FAILED', 401, 'Email atau kata sandi tidak sesuai.');
  }

  if (user.status === 'blocked') {
    await recordLoginAttempt(email, input.ip, false, meta);
    throw new AppError('ACCOUNT_BLOCKED', 403, 'Akun Anda diblokir. Hubungi dukungan Connect.');
  }

  await recordLoginAttempt(email, input.ip, true, meta);

  // Satu akun, satu sesi: refresh token dari perangkat/sesi sebelumnya dicabut supaya
  // tidak bisa dipakai menukar access token baru setelah login ini.
  await revokeAllRefreshTokens('customer', user.id);

  return buildSession(user);
}

/**
 * Nomor telepon diseragamkan ke format lokal `08xx` sehingga `+62`/`62`/`0`
 * dianggap akun yang sama (penyimpanan database memakai format lokal).
 */
export function normalizeIndonesianPhone(value: string): string {
  const raw = value.trim().replace(/[\s-]/g, '');
  if (raw.startsWith('+62')) return `0${raw.slice(3)}`;
  if (raw.startsWith('62')) return `0${raw.slice(2)}`;
  return raw;
}

/** Kandidat penyimpanan telepon agar lookup tetap cocok meski format data berbeda. */
function phoneCandidates(value: string): string[] {
  const raw = value.trim().replace(/[\s-]/g, '');
  const local = normalizeIndonesianPhone(raw);
  const e164 = local.startsWith('0') ? `+62${local.slice(1)}` : raw;
  return [...new Set([raw, local, e164])];
}

export interface RegisterDriverInput {
  name: string;
  phone: string;
  password: string;
  vehicleType: string;
  plateNumber: string;
  ip: string;
}

/**
 * Pendaftaran mandiri driver dari aplikasi (`POST /api/v1/driver/auth/register`).
 *
 * Akun lahir berstatus `pending`: dokumennya belum ada, jadi tidak ada yang boleh ia lakukan
 * selain masuk dan mengunggah KTP/SIM/STNK. Sesi tetap diberikan supaya aplikasi bisa
 * membawa driver langsung ke layar unggah dokumen, bukan menyuruhnya masuk lagi dengan akun
 * yang baru saja ia buat.
 *
 * Nomor telepon disimpan ternormalisasi (`08xx`) dan dicek lewat kandidat format, karena
 * `+62`/`62`/`0` untuk nomor yang sama harus dianggap sudah terdaftar.
 */
export async function registerDriver(input: RegisterDriverInput): Promise<DriverSession> {
  await enforceRateLimit({
    bucket: `auth:driver-register:ip:${input.ip}`,
    limit: 10,
    windowSeconds: 60,
  });

  const phone = normalizeIndonesianPhone(input.phone);

  const [phoneTaken] = await db
    .select({ id: drivers.id })
    .from(drivers)
    .where(inArray(drivers.phone, phoneCandidates(phone)))
    .limit(1);
  if (phoneTaken) {
    throw conflict('PHONE_TAKEN', 'Nomor telepon ini sudah terdaftar. Masuk dengan nomor tersebut.');
  }

  const passwordHash = await hashPassword(input.password);

  const [created] = await db
    .insert(drivers)
    .values({
      id: randomUUID(),
      name: input.name.trim(),
      phone,
      passwordHash,
      vehicleType: input.vehicleType,
      plateNumber: input.plateNumber,
      status: 'pending',
    })
    .returning();

  if (!created) {
    throw businessError('REGISTER_FAILED', 'Pendaftaran gagal. Coba lagi sebentar lagi.');
  }

  const [accessToken, refreshToken] = await Promise.all([
    signAccessToken({ subjectId: created.id, role: 'driver' }),
    issueRefreshToken('driver', created.id),
  ]);

  return {
    driver: toDriverDTO(created),
    access_token: accessToken,
    refresh_token: refreshToken,
    expires_in: ACCESS_TOKEN_TTL_SECONDS,
  };
}

/**
 * Login aplikasi driver (telepon + password, realm `connect-driver`).
 * `status: 'pending'` tetap boleh masuk supaya aplikasi bisa menampilkan layar
 * "menunggu verifikasi"; hanya `suspended` yang ditolak.
 */
export async function loginDriver(input: {
  phone: string;
  password: string;
  ip: string;
  userAgent?: string | undefined;
  device?: LoginDevice | undefined;
}): Promise<DriverSession> {
  await enforceRateLimit({ bucket: `auth:driver-login:ip:${input.ip}`, limit: 10, windowSeconds: 60 });

  const candidates = phoneCandidates(input.phone);
  await assertAccountNotLocked(normalizeIndonesianPhone(input.phone));

  const [driver] = await db
    .select()
    .from(drivers)
    .where(inArray(drivers.phone, candidates))
    .limit(1);

  const meta = { userAgent: input.userAgent, device: input.device };

  // Tanpa password_hash (baris lama / dibuat admin tanpa kata sandi) dianggap salah.
  const passwordMatches =
    driver?.passwordHash && !driver.deletedAt
      ? await verifyPassword(driver.passwordHash, input.password)
      : false;

  if (!driver || !passwordMatches || driver.deletedAt) {
    await recordLoginAttempt(normalizeIndonesianPhone(input.phone), input.ip, false, meta);
    throw new AppError('LOGIN_FAILED', 401, 'Nomor telepon atau kata sandi tidak sesuai.');
  }

  if (driver.status === 'suspended') {
    await recordLoginAttempt(normalizeIndonesianPhone(input.phone), input.ip, false, meta);
    throw new AppError('DRIVER_SUSPENDED', 403, 'Akun driver ditangguhkan. Hubungi admin Connect.');
  }

  await recordLoginAttempt(normalizeIndonesianPhone(input.phone), input.ip, true, meta);

  // Satu akun, satu sesi — sama seperti penumpang: sesi driver lama dicabut di sini.
  await revokeAllRefreshTokens('driver', driver.id);

  const [accessToken, refreshToken] = await Promise.all([
    signAccessToken({ subjectId: driver.id, role: 'driver' }),
    issueRefreshToken('driver', driver.id),
  ]);

  return {
    driver: toDriverDTO(driver),
    access_token: accessToken,
    refresh_token: refreshToken,
    expires_in: ACCESS_TOKEN_TTL_SECONDS,
  };
}

export interface GoogleSignInInput {
  /** ID token utuh dari `google_sign_in`; diverifikasi di sini, tidak pernah dipercaya apa adanya. */
  idToken: string;
  ip: string;
  userAgent?: string | undefined;
  device?: LoginDevice | undefined;
  /**
   * Data kendaraan yang dikirim klien **hanya saat akun Google belum punya baris driver**
   * (server menjawab `GOOGLE_PROFILE_REQUIRED` untuk memintanya). Tanpa ini, tidak ada
   * satupun field yang boleh ditebak dari token — terutama nomor telepon, identitas utama
   * driver.
   */
  profile?:
    | { name: string; phone: string; plateNumber: string; vehicleType: string }
    | undefined;
}

/**
 * Masuk lewat Google (`POST /api/v1/driver/auth/google`) — pola register-or-login.
 *
 * Dua kemungkinan hasil:
 *
 * 1. **Sudah ada baris driver dengan `google_sub` ini** → sesi diterbitkan seperti login
 *    biasa (hanya `suspended` yang ditolak; `pending` tetap boleh masuk untuk unggah dokumen).
 * 2. **Belum ada** → baris baru dibuat **hanya kalau klien mengirim data kendaraan yang
 *    lengkap**; kalau tidak, server menjawab `GOOGLE_PROFILE_REQUIRED` dan tidak membuat
 *    apa pun. Klien lalu menampilkan formulir pendaftaran dan mengulang permintaan yang sama.
 *
 * Kenapa tidak menautkan ke driver lama berdasarkan nomor telepon: nomor itu bisa diketik
 * siapa pun, sehingga penautan otomatis berarti akun penumpang/driver orang lain bisa diambil
 * alih oleh akun Google siapa pun yang mengetahui nomornya. Konflik nomor dijawab `PHONE_TAKEN`
 * supaya pemilik aslinya masuk dengan cara lamanya.
 */
export async function signInDriverWithGoogle(input: GoogleSignInInput): Promise<DriverSession> {
  await enforceRateLimit({
    bucket: `auth:driver-google:ip:${input.ip}`,
    limit: 10,
    windowSeconds: 60,
  });

  const identity = await verifyGoogleIdToken(input.idToken, { clientIds: googleClientIds() });
  const meta = { userAgent: input.userAgent, device: input.device };

  const [existing] = await db
    .select()
    .from(drivers)
    .where(eq(drivers.googleSub, identity.sub))
    .limit(1);

  if (existing) {
    if (existing.deletedAt) {
      throw new AppError(
        'ACCOUNT_DELETED',
        403,
        'Akun Google ini sudah dihapus. Hubungi admin Connect.',
      );
    }
    if (existing.status === 'suspended') {
      await recordLoginAttempt(identity.email, input.ip, false, meta);
      throw new AppError('DRIVER_SUSPENDED', 403, 'Akun driver ditangguhkan. Hubungi admin Connect.');
    }

    await recordLoginAttempt(identity.email, input.ip, true, meta);
    // Satu akun, satu sesi — sama seperti login telepon: sesi lama dicabut di sini.
    await revokeAllRefreshTokens('driver', existing.id);

    return buildDriverSession(existing);
  }

  if (!input.profile) {
    throw conflict('GOOGLE_PROFILE_REQUIRED', 'Lengkapi data kendaraan untuk menyelesaikan pendaftaran.');
  }

  const phone = normalizeIndonesianPhone(input.profile.phone);
  const [phoneTaken] = await db
    .select({ id: drivers.id })
    .from(drivers)
    .where(inArray(drivers.phone, phoneCandidates(phone)))
    .limit(1);
  if (phoneTaken) {
    throw conflict('PHONE_TAKEN', 'Nomor telepon ini sudah terdaftar. Masuk dengan nomor tersebut.');
  }

  const [emailTaken] = await db
    .select({ id: drivers.id })
    .from(drivers)
    .where(eq(drivers.email, identity.email))
    .limit(1);
  if (emailTaken) {
    throw conflict(
      'GOOGLE_ACCOUNT_CONFLICT',
      'Email Google ini sudah terhubung ke akun lain. Hubungi admin Connect.',
    );
  }

  const [created] = await db
    .insert(drivers)
    .values({
      id: randomUUID(),
      name: input.profile.name.trim(),
      phone,
      // Tanpa kata sandi: pemiliknya masuk lewat Google. Admin bisa menambahkan sandi
      // kalau diperlukan (baris lama tanpa `password_hash` memang didukung sejak awal).
      passwordHash: null,
      vehicleType: input.profile.vehicleType,
      plateNumber: input.profile.plateNumber,
      status: 'pending',
      googleSub: identity.sub,
      email: identity.email,
    })
    .returning();

  if (!created) {
    throw businessError('REGISTER_FAILED', 'Pendaftaran gagal. Coba lagi sebentar lagi.');
  }

  await recordLoginAttempt(identity.email, input.ip, true, meta);

  return buildDriverSession(created);
}

/** Menerbitkan pasangan token untuk satu baris driver. */
async function buildDriverSession(driver: DriverRow): Promise<DriverSession> {
  const [accessToken, refreshToken] = await Promise.all([
    signAccessToken({ subjectId: driver.id, role: 'driver' }),
    issueRefreshToken('driver', driver.id),
  ]);

  return {
    driver: toDriverDTO(driver),
    access_token: accessToken,
    refresh_token: refreshToken,
    expires_in: ACCESS_TOKEN_TTL_SECONDS,
  };
}

/**
 * Rotasi refresh token lintas realm: `customer` (connect-mobile) maupun
 * `driver` (connect-driver). Token lama dicabut supaya tidak bisa dipakai dua kali.
 */
export async function refreshSession(refreshToken: string): Promise<{
  access_token: string;
  refresh_token: string;
  expires_in: number;
}> {
  const resolved = await resolveRefreshToken(refreshToken);
  if (!resolved) throw unauthorized('Sesi sudah berakhir. Silakan masuk kembali.');

  if (resolved.subjectType === 'customer') {
    const [user] = await db.select().from(users).where(eq(users.id, resolved.subjectId)).limit(1);
    if (!user || user.deletedAt || user.status === 'blocked') {
      throw unauthorized('Sesi sudah berakhir. Silakan masuk kembali.');
    }
  } else {
    const [driver] = await db.select().from(drivers).where(eq(drivers.id, resolved.subjectId)).limit(1);
    if (!driver || driver.deletedAt || driver.status === 'suspended') {
      throw unauthorized('Sesi sudah berakhir. Silakan masuk kembali.');
    }
  }

  await revokeRefreshToken(refreshToken);
  const [accessToken, newRefreshToken] = await Promise.all([
    signAccessToken({ subjectId: resolved.subjectId, role: resolved.subjectType }),
    issueRefreshToken(resolved.subjectType, resolved.subjectId),
  ]);

  return {
    access_token: accessToken,
    refresh_token: newRefreshToken,
    expires_in: ACCESS_TOKEN_TTL_SECONDS,
  };
}

/**
 * Cabut refresh token. `expectedSubjectId` (bila diisi) memastikan token memang
 * milik pemanggil — dipakai endpoint logout driver.
 */
export async function logoutSession(
  refreshToken: string | null,
  expectedSubjectId?: string,
): Promise<void> {
  if (!refreshToken) return;

  if (expectedSubjectId) {
    const resolved = await resolveRefreshToken(refreshToken);
    if (!resolved || resolved.subjectId !== expectedSubjectId) return;
  }

  await revokeRefreshToken(refreshToken);
}

export async function getCustomerProfile(userId: string) {
  const [user] = await db.select().from(users).where(eq(users.id, userId)).limit(1);
  if (!user) throw unauthorized();

  return toCustomerDTO(user, await getWalletBalance(userId));
}

export interface UpdateCustomerProfileInput {
  userId: string;
  name: string;
  phone: string;
}

/**
 * Menyimpan perubahan nama & telepon penumpang.
 *
 * Telepon dicek keunikannya **tanpa** membandingkan dengan diri sendiri (`ne`): menyimpan nomor
 * yang tidak berubah tidak boleh ditolak seolah dipakai orang lain. Bila barisnya tidak ada
 * (mis. akun dihapus setelah token diterbitkan), jawabannya `401`, bukan perubahan diam-diam.
 */
export async function updateCustomerProfile(input: UpdateCustomerProfileInput) {
  const phone = input.phone.trim();

  const [taken] = await db
    .select({ id: users.id })
    .from(users)
    .where(and(eq(users.phone, phone), ne(users.id, input.userId)))
    .limit(1);
  if (taken) throw conflict('PHONE_TAKEN', 'Nomor telepon ini sudah dipakai akun lain.');

  const [updated] = await db
    .update(users)
    .set({ name: input.name.trim(), phone, updatedAt: new Date() })
    .where(eq(users.id, input.userId))
    .returning();

  if (!updated) throw unauthorized();

  return toCustomerDTO(updated, await getWalletBalance(updated.id));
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
    await recordLoginAttempt(email, input.ip, false, { userAgent: input.userAgent });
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
    await recordLoginAttempt(email, input.ip, false, { userAgent: input.userAgent });
    throw new AppError('STAFF_INACTIVE', 403, 'Akun ini tidak bisa dipakai lagi. Hubungi admin.');
  }

  await recordLoginAttempt(email, input.ip, true, { userAgent: input.userAgent });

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
