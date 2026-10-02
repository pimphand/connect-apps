import { describe, expect, it } from 'vitest';

import { visibleNavItems } from '@/lib/navigation';

describe('visibleNavItems — penanda sidebar', () => {
  it('menempelkan jumlah antrean ke menu yang sesuai', () => {
    const items = visibleNavItems('admin', '/dashboard', {
      '/dashboard/drivers': 3,
      '/dashboard/topups': 2,
    });

    expect(items.find((item) => item.url === '/dashboard/drivers')?.badge).toBe(3);
    expect(items.find((item) => item.url === '/dashboard/topups')?.badge).toBe(2);
    expect(items.find((item) => item.url === '/dashboard/orders')?.badge).toBeUndefined();
  });

  it('tidak menempelkan penanda untuk jumlah nol', () => {
    const items = visibleNavItems('admin', '/dashboard', { '/dashboard/topups': 0 });

    expect(items.find((item) => item.url === '/dashboard/topups')?.badge).toBeUndefined();
  });

  it('menu yang tidak terlihat oleh role tetap tersembunyi walau ada antrean', () => {
    // Support tidak punya izin driver:read maupun topup:read.
    const items = visibleNavItems('support', '/dashboard', {
      '/dashboard/drivers': 9,
      '/dashboard/topups': 4,
    });

    expect(items.some((item) => item.url === '/dashboard/drivers')).toBe(false);
    expect(items.some((item) => item.url === '/dashboard/topups')).toBe(false);
  });

  it('tanpa peta penanda, tidak ada menu yang membawa badge', () => {
    const items = visibleNavItems('admin', '/dashboard');

    expect(items.every((item) => item.badge === undefined)).toBe(true);
  });
});
