import { randomUUID } from 'node:crypto';

import { eq } from 'drizzle-orm';

import { db } from '@/db/client';
import { staffUsers } from '@/db/schema';
import { conflict, notFound } from '@/lib/http/errors';
import { hashPassword } from '@/lib/auth/password';
import { revokeStaffSessions } from '@/lib/auth/session';
import type { StaffRole } from '@/lib/auth/rbac';

import { recordAudit } from './audit.service';
import { toStaffDTO, type StaffDTO, type StaffRow } from './dto';

const INACTIVE_STATUSES: readonly StaffRow['status'][] = ['suspended'];

export interface CreateStaffInput {
  name: string;
  email: string;
  password: string;
  role: StaffRole;
}

/** Dipakai scripts/create-staff.ts. Tidak ada pendaftaran staff lewat browser. */
export async function createStaff(input: CreateStaffInput): Promise<StaffDTO> {
  const email = input.email.trim().toLowerCase();

  const [existing] = await db.select({ id: staffUsers.id }).from(staffUsers).where(eq(staffUsers.email, email)).limit(1);
  if (existing) throw conflict('STAFF_EMAIL_TAKEN', 'Email staff ini sudah terdaftar.');

  const [created] = await db
    .insert(staffUsers)
    .values({
      id: randomUUID(),
      name: input.name.trim(),
      email,
      passwordHash: await hashPassword(input.password),
      role: input.role,
      status: 'active',
    })
    .returning();

  if (!created) throw notFound('Gagal membuat akun staff.');

  return toStaffDTO(created);
}

export async function listStaff(): Promise<StaffDTO[]> {
  const rows = await db.select().from(staffUsers).orderBy(staffUsers.name);
  return rows.map(toStaffDTO);
}

export async function getStaffById(staffId: string): Promise<StaffRow> {
  const [row] = await db.select().from(staffUsers).where(eq(staffUsers.id, staffId)).limit(1);
  if (!row) throw notFound('Akun staff tidak ditemukan.');

  return row;
}

/** Menonaktifkan staff sekaligus mencabut semua sesinya. */
export async function setStaffActive(input: {
  actor: { id: string };
  staffId: string;
  active: boolean;
  ip: string | null;
}): Promise<StaffDTO> {
  const staff = await getStaffById(input.staffId);
  const nextStatus: StaffRow['status'] = input.active ? 'active' : 'suspended';

  if (staff.status === nextStatus) {
    throw conflict('STAFF_STATUS_UNCHANGED', 'Status akun ini sudah sesuai.');
  }
  if (INACTIVE_STATUSES.includes(nextStatus) && staff.id === input.actor.id) {
    throw conflict('STAFF_SELF_DEACTIVATION', 'Anda tidak bisa menonaktifkan akun sendiri.');
  }

  const [updated] = await db
    .update(staffUsers)
    .set({ status: nextStatus, updatedAt: new Date() })
    .where(eq(staffUsers.id, staff.id))
    .returning();

  if (!input.active) await revokeStaffSessions(staff.id);

  await recordAudit({
    staffUserId: input.actor.id,
    action: input.active ? 'staff.create' : 'staff.revoke',
    entityType: 'staff_user',
    entityId: staff.id,
    before: { status: staff.status },
    after: { status: nextStatus },
    ip: input.ip,
  });

  return toStaffDTO(updated ?? { ...staff, status: nextStatus });
}
