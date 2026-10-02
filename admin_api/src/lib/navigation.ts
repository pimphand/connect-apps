import { hasPermission, type StaffRole } from '@/lib/auth/rbac';

export const NAV_ICONS = [
  'dashboard',
  'orders',
  'drivers',
  'customers',
  'vouchers',
  'payments',
  'topups',
  'settings',
  'audit',
] as const;

export type NavIcon = (typeof NAV_ICONS)[number];

export interface NavDefinition {
  title: string;
  url: string;
  icon: NavIcon;
  group: string;
  permission: string;
}

const NAV_DEFINITIONS: readonly NavDefinition[] = [
  { title: 'Ringkasan', url: '/dashboard', icon: 'dashboard', group: 'Operasional', permission: 'order:read' },
  { title: 'Order', url: '/dashboard/orders', icon: 'orders', group: 'Operasional', permission: 'order:read' },
  { title: 'Driver', url: '/dashboard/drivers', icon: 'drivers', group: 'Operasional', permission: 'driver:read' },
  { title: 'Penumpang', url: '/dashboard/customers', icon: 'customers', group: 'Operasional', permission: 'user:read' },
  { title: 'Voucher', url: '/dashboard/vouchers', icon: 'vouchers', group: 'Operasional', permission: 'voucher:read' },
  { title: 'Pembayaran', url: '/dashboard/payments', icon: 'payments', group: 'Keuangan', permission: 'payment:read' },
  { title: 'Top up driver', url: '/dashboard/topups', icon: 'topups', group: 'Keuangan', permission: 'topup:read' },
  { title: 'Pengaturan tarif', url: '/dashboard/settings', icon: 'settings', group: 'Sistem', permission: 'fare:read' },
  { title: 'Audit log', url: '/dashboard/audit', icon: 'audit', group: 'Sistem', permission: 'audit:read' },
];

export interface NavItem {
  title: string;
  url: string;
  icon: NavIcon;
  group: string;
  active: boolean;
  /** Jumlah item yang butuh tindakan staf (mis. top up menunggu pembayaran). Kosong = tidak ada. */
  badge?: number;
}

export function visibleNavItems(
  role: StaffRole,
  currentPath: string,
  badges: Record<string, number> = {},
): NavItem[] {
  return NAV_DEFINITIONS.filter((item) => hasPermission(role, item.permission)).map((item) => {
    const badge = badges[item.url];

    return {
      title: item.title,
      url: item.url,
      icon: item.icon,
      group: item.group,
      active: item.url === '/dashboard' ? currentPath === '/dashboard' : currentPath.startsWith(item.url),
      ...(badge && badge > 0 ? { badge } : {}),
    };
  });
}
