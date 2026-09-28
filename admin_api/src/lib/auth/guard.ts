import { forbidden, unauthorized } from '@/lib/http/errors';

import type { StaffPrincipal } from './session';

/** Middleware sudah mengisi locals.staff untuk /dashboard/* dan /api/dashboard/*. */
export function requireStaff(locals: App.Locals): StaffPrincipal {
  if (!locals.staff) throw unauthorized();

  return locals.staff;
}

export function requireActiveStaff(locals: App.Locals): StaffPrincipal {
  const staff = requireStaff(locals);

  if (staff.status !== 'active') {
    throw forbidden('Akun ini tidak aktif. Hubungi admin.');
  }

  return staff;
}
