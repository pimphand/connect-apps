import { describe, expect, it } from 'vitest';

import { computeFare } from '@/server/fare.service';

const RULES = { baseFare: 6000, perKm: 3000, minFare: 10000, platformFee: 1500 };

describe('computeFare', () => {
  it('menghitung tarif dasar + jarak + biaya platform', () => {
    const result = computeFare(RULES, { distanceMeters: 5000, discount: 0 });

    expect(result.base_fare).toBe(6000);
    expect(result.distance_fare).toBe(15000);
    expect(result.subtotal).toBe(21000);
    expect(result.platform_fee).toBe(1500);
    expect(result.total).toBe(22500);
  });

  it('memberlakukan tarif minimum untuk jarak 0 meter', () => {
    const result = computeFare(RULES, { distanceMeters: 0, discount: 0 });

    expect(result.distance_fare).toBe(0);
    expect(result.subtotal).toBe(10000);
    expect(result.total).toBe(11500);
  });

  it('membulatkan tarif jarak ke rupiah utuh', () => {
    const result = computeFare(RULES, { distanceMeters: 1234, discount: 0 });

    expect(result.distance_fare).toBe(Math.round((3000 * 1234) / 1000));
    expect(Number.isInteger(result.total)).toBe(true);
  });

  it('tidak pernah menghasilkan total negatif walau diskon lebih besar', () => {
    const result = computeFare(RULES, { distanceMeters: 2000, discount: 1_000_000 });

    expect(result.total).toBe(0);
    expect(result.discount).toBe(RULES.baseFare + result.distance_fare + RULES.platformFee);
  });

  it('menolak jarak negatif atau bukan bilangan bulat', () => {
    expect(() => computeFare(RULES, { distanceMeters: -1, discount: 0 })).toThrow();
    expect(() => computeFare(RULES, { distanceMeters: 10.5, discount: 0 })).toThrow();
  });

  it('menolak jarak melebihi batas layanan', () => {
    expect(() => computeFare(RULES, { distanceMeters: 250_000, discount: 0 })).toThrow();
  });
});
