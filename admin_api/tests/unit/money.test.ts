import { describe, expect, it } from 'vitest';

import { assertRupiah, formatRupiah, parseRupiah } from '@/lib/money';

describe('uang rupiah utuh', () => {
  it('memformat dengan pemisah ribuan titik', () => {
    expect(formatRupiah(90000)).toBe('Rp90.000');
    expect(formatRupiah(0)).toBe('Rp0');
    expect(formatRupiah(1_500_000)).toBe('Rp1.500.000');
    expect(formatRupiah(-2500)).toBe('-Rp2.500');
  });

  it('menolak nilai pecahan', () => {
    expect(() => assertRupiah(1500.5)).toThrow();
    expect(assertRupiah(1500)).toBe(1500);
  });

  it('membaca input pengguna dengan pemisah dan simbol', () => {
    expect(parseRupiah('Rp90.000')).toBe(90000);
    expect(parseRupiah('1.500.000')).toBe(1500000);
    expect(parseRupiah('bukan angka')).toBeNull();
  });
});
