import { describe, expect, it } from 'vitest';

import { computeVoucherDiscount } from '@/server/voucher.service';

describe('computeVoucherDiscount', () => {
  it('memotong nilai tetap', () => {
    expect(computeVoucherDiscount({ type: 'fixed', value: 20000, maxDiscount: null }, 50000)).toBe(20000);
  });

  it('tidak melebihi tarif', () => {
    expect(computeVoucherDiscount({ type: 'fixed', value: 20000, maxDiscount: null }, 12000)).toBe(12000);
  });

  it('menghitung persentase dan membulatkan', () => {
    expect(computeVoucherDiscount({ type: 'percent', value: 15, maxDiscount: null }, 40000)).toBe(6000);
    expect(computeVoucherDiscount({ type: 'percent', value: 33, maxDiscount: null }, 10001)).toBe(3300);
  });

  it('membatasi persentase dengan maksimum diskon', () => {
    expect(computeVoucherDiscount({ type: 'percent', value: 50, maxDiscount: 15000 }, 100000)).toBe(15000);
  });

  it('tidak pernah negatif', () => {
    expect(computeVoucherDiscount({ type: 'fixed', value: -5000, maxDiscount: null }, 30000)).toBe(0);
  });
});
