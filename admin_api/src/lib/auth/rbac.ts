import { forbidden } from '@/lib/http/errors';

export const STAFF_ROLES = ['admin', 'ops', 'finance', 'support'] as const;
export type StaffRole = (typeof STAFF_ROLES)[number];

const PERMISSIONS: Record<StaffRole, readonly string[]> = {
  admin: ['*'],
  // 'simulation:run' terpisah dari 'order:*' karena halaman simulasi menjalankan
  // perjalanan lengkap (termasuk menggerakkan driver) atas nama penumpang & driver.
  // ops dapat 'topup:read' saja: mereka menerima keluhan driver, tapi uang tetap milik finance.
  ops: [
    'order:*',
    'driver:*',
    'voucher:*',
    'user:read',
    'user:block',
    'simulation:run',
    'topup:read',
    // Radius tawaran boleh dibaca ops (mereka yang menerima keluhan driver), tetapi
    // hanya admin yang boleh mengubahnya karena angkanya berlaku untuk semua driver.
    'settings:read',
  ],
  finance: ['payment:*', 'topup:*', 'order:read', 'refund:approve'],
  support: ['order:read', 'order:note', 'user:read'],
};

export const ROLE_LABELS: Record<StaffRole, string> = {
  admin: 'Admin',
  ops: 'Operasional',
  finance: 'Keuangan',
  support: 'Dukungan',
};

export function permissionsFor(role: StaffRole): readonly string[] {
  return PERMISSIONS[role];
}

export function hasPermission(role: StaffRole, permission: string): boolean {
  const granted = PERMISSIONS[role];

  return granted.some((rule) => {
    if (rule === '*') return true;
    if (rule === permission) return true;
    // "order:*" mengizinkan "order:cancel"
    const [scope, action] = rule.split(':');
    const [requestedScope, requestedAction] = permission.split(':');
    return action === '*' && scope === requestedScope && Boolean(requestedAction);
  });
}

export function assertPermission(role: StaffRole, permission: string): void {
  if (!hasPermission(role, permission)) {
    throw forbidden(`Role ${role} tidak berwenang melakukan ${permission}.`);
  }
}
