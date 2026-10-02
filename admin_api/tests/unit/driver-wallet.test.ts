import { describe, expect, it } from 'vitest';

import { driverSettlementPlan } from '@/server/driver-wallet.service';

/**
 * Aturan uang driver — bagian paling mahal kalau salah, jadi diuji langsung tanpa
 * database. Angka-angka ini yang dipakai baik oleh penyelesaian sesungguhnya maupun
 * pratinjau di halaman simulasi, jadi keduanya tidak bisa berbeda tafsir.
 */
describe('pembagian uang penyelesaian order', () => {
  it('ConnectPay: penumpang bayar lewat platform, driver menerima total dikurangi biaya layanan', () => {
    const plan = driverSettlementPlan({
      paymentMethod: 'connectpay',
      platformFee: 2_000,
      paidAmount: 22_000,
    });

    expect(plan).toEqual({ payment_method: 'connectpay', earning: 20_000, charge: 0 });
  });

  it('Midtrans: uang dipegang platform, jadi driver menerima total dikurangi biaya layanan', () => {
    const plan = driverSettlementPlan({
      paymentMethod: 'midtrans',
      platformFee: 2_000,
      paidAmount: 22_000,
    });

    expect(plan).toEqual({ payment_method: 'midtrans', earning: 20_000, charge: 0 });
  });

  it('tunai: penumpang bayar ke driver, jadi yang ditagih ke saldo driver hanya biaya layanan', () => {
    const plan = driverSettlementPlan({
      paymentMethod: 'cash',
      platformFee: 2_000,
      paidAmount: 22_000,
    });

    expect(plan).toEqual({ payment_method: 'cash', earning: 0, charge: 2_000 });
  });

  it('tidak pernah membuat driver berutang: biaya layanan lebih besar dari nilai bayar tetap dibatasi nol', () => {
    const plan = driverSettlementPlan({
      paymentMethod: 'connectpay',
      platformFee: 25_000,
      paidAmount: 5_000,
    });

    expect(plan.earning).toBe(0);
    expect(plan.charge).toBe(0);
  });

  it('biaya layanan negatif dari data rusak diperlakukan sebagai nol', () => {
    const plan = driverSettlementPlan({
      paymentMethod: 'cash',
      platformFee: -1,
      paidAmount: 10_000,
    });

    expect(plan.charge).toBe(0);
  });

  it('biaya layanan nol tidak menghasilkan mutasi apa pun di kedua metode', () => {
    expect(
      driverSettlementPlan({ paymentMethod: 'cash', platformFee: 0, paidAmount: 15_000 }).charge,
    ).toBe(0);
    expect(
      driverSettlementPlan({ paymentMethod: 'connectpay', platformFee: 0, paidAmount: 15_000 })
        .earning,
    ).toBe(15_000);
  });
});
