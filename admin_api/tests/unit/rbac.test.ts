import { describe, expect, it } from 'vitest';

import { AppError } from '@/lib/http/errors';
import { assertPermission, hasPermission } from '@/lib/auth/rbac';

describe('RBAC staff', () => {
  it('admin boleh melakukan semua aksi', () => {
    expect(hasPermission('admin', 'refund:approve')).toBe(true);
    expect(hasPermission('admin', 'fare:update')).toBe(true);
    expect(hasPermission('admin', 'audit:read')).toBe(true);
  });

  it('ops mengurus order, driver, dan voucher', () => {
    expect(hasPermission('ops', 'order:cancel')).toBe(true);
    expect(hasPermission('ops', 'driver:suspend')).toBe(true);
    expect(hasPermission('ops', 'voucher:create')).toBe(true);
    expect(hasPermission('ops', 'payment:read')).toBe(false);
    expect(hasPermission('ops', 'audit:read')).toBe(false);
  });

  it('finance hanya menyentuh pembayaran dan refund', () => {
    expect(hasPermission('finance', 'payment:read')).toBe(true);
    expect(hasPermission('finance', 'refund:approve')).toBe(true);
    expect(hasPermission('finance', 'order:read')).toBe(true);
    expect(hasPermission('finance', 'order:cancel')).toBe(false);
    expect(hasPermission('finance', 'driver:suspend')).toBe(false);
  });

  it('support hanya membaca dan menambah catatan', () => {
    expect(hasPermission('support', 'order:read')).toBe(true);
    expect(hasPermission('support', 'order:note')).toBe(true);
    expect(hasPermission('support', 'user:read')).toBe(true);
    expect(hasPermission('support', 'order:cancel')).toBe(false);
    expect(hasPermission('support', 'refund:approve')).toBe(false);
  });

  it('menolak izin dengan error 403', () => {
    expect(() => assertPermission('support', 'refund:approve')).toThrow(AppError);
    try {
      assertPermission('support', 'refund:approve');
    } catch (error) {
      expect(error).toBeInstanceOf(AppError);
      expect((error as AppError).status).toBe(403);
      expect((error as AppError).code).toBe('FORBIDDEN');
    }
  });
});
