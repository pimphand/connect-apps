import { describe, expect, it } from 'vitest';

import { driverLoginSchema } from '@/schemas/auth';
import { driverAvailableOrdersQuerySchema, driverOrderListQuerySchema } from '@/schemas/drivers';
import { normalizeIndonesianPhone } from '@/server/auth.service';

describe('normalisasi nomor telepon driver', () => {
  it('menyeragamkan format ke pola lokal 08xx', () => {
    expect(normalizeIndonesianPhone('081298765401')).toBe('081298765401');
    expect(normalizeIndonesianPhone('+6281298765401')).toBe('081298765401');
    expect(normalizeIndonesianPhone('6281298765401')).toBe('081298765401');
    expect(normalizeIndonesianPhone(' 0812 9876-5401 ')).toBe('081298765401');
  });

  it('membiarkan nilai yang tidak punya prefiks negara apa adanya', () => {
    expect(normalizeIndonesianPhone('0812')).toBe('0812');
    expect(normalizeIndonesianPhone('8123456789')).toBe('8123456789');
  });
});

describe('skema login driver', () => {
  it('menerima nomor Indonesia dan kata sandi apa adanya', () => {
    expect(driverLoginSchema.safeParse({ phone: '+6281298765401', password: 'rahasia123' }).success).toBe(true);
    expect(driverLoginSchema.safeParse({ phone: '081298765401', password: 'rahasia123' }).success).toBe(true);
  });

  it('menolak nomor yang bukan nomor Indonesia', () => {
    const result = driverLoginSchema.safeParse({ phone: '12345', password: 'rahasia123' });
    expect(result.success).toBe(false);
  });

  it('menolak kata sandi kosong', () => {
    expect(driverLoginSchema.safeParse({ phone: '081298765401', password: '' }).success).toBe(false);
  });
});

describe('skema query order masuk driver', () => {
  it('membiarkan radius kosong dan mengisi default limit 20', () => {
    const parsed = driverAvailableOrdersQuerySchema.parse({});
    // Radius tidak punya default di klien/skema: kosong = ikut pengaturan dashboard
    // (`getOfferRadiusMeters`), supaya angkanya tidak dipatok di dua tempat.
    expect(parsed.radius_meters).toBeUndefined();
    expect(parsed.limit).toBe(20);
  });

  it('mengubah query string menjadi angka', () => {
    const parsed = driverAvailableOrdersQuerySchema.parse({
      lat: '-6.914744',
      lng: '107.60111',
      radius_meters: '8000',
      limit: '5',
    });
    expect(parsed).toEqual({ lat: -6.914744, lng: 107.60111, radius_meters: 8000, limit: 5 });
  });

  it('menolak radius di luar batas dan koordinat salah', () => {
    expect(driverAvailableOrdersQuerySchema.safeParse({ radius_meters: 99999 }).success).toBe(false);
    expect(driverAvailableOrdersQuerySchema.safeParse({ lat: 91 }).success).toBe(false);
    expect(driverAvailableOrdersQuerySchema.safeParse({ limit: 0 }).success).toBe(false);
  });
});

describe('skema daftar order driver', () => {
  it('menerima filter status order dan kursor', () => {
    const parsed = driverOrderListQuerySchema.parse({ status: 'trip_started', cursor: 'abc', limit: '10' });
    expect(parsed).toEqual({ status: 'trip_started', cursor: 'abc', limit: 10 });
  });

  it('menolak status yang bukan bagian dari enum order', () => {
    expect(driverOrderListQuerySchema.safeParse({ status: 'nyasar' }).success).toBe(false);
  });
});
