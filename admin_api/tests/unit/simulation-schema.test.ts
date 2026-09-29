import { describe, expect, it } from 'vitest';

import {
  simulationActionSchema,
  simulationCreateSchema,
  simulationTopUpSchema,
} from '@/schemas/simulation';

const ORDER_ID = '11111111-1111-4111-8111-111111111111';
const DRIVER_ID = '22222222-2222-4222-8222-222222222222';
const CUSTOMER_ID = '33333333-3333-4333-8333-333333333333';

describe('skema aksi simulasi', () => {
  it('menerima assign_driver beserta titik awal driver', () => {
    const parsed = simulationActionSchema.parse({
      action: 'assign_driver',
      driver_id: DRIVER_ID,
      position: { lat: -7.7956, lng: 110.3695 },
    });

    expect(parsed.action).toBe('assign_driver');
  });

  it('menerima move hanya dengan posisi', () => {
    const parsed = simulationActionSchema.parse({
      action: 'move',
      position: { lat: -7.79, lng: 110.36 },
    });

    expect(parsed).toEqual({ action: 'move', position: { lat: -7.79, lng: 110.36 } });
  });

  it('menerima pickup & complete tanpa field tambahan', () => {
    expect(simulationActionSchema.parse({ action: 'pickup' })).toEqual({ action: 'pickup' });
    expect(simulationActionSchema.parse({ action: 'complete' })).toEqual({ action: 'complete' });
  });

  it('menolak aksi yang tidak dikenal', () => {
    expect(
      simulationActionSchema.safeParse({ action: 'teleport', position: { lat: 0, lng: 0 } })
        .success,
    ).toBe(false);
  });

  it('menolak aksi yang keliru bentuknya — mis. piksel di luar rentang koordinat', () => {
    expect(
      simulationActionSchema.safeParse({ action: 'move', position: { lat: -91, lng: 0 } }).success,
    ).toBe(false);
    expect(
      simulationActionSchema.safeParse({ action: 'move', position: { lat: 0, lng: 181 } }).success,
    ).toBe(false);
    // `assign_driver` wajib punya driver: tanpa id, permintaan tidak berarti apa-apa.
    expect(
      simulationActionSchema.safeParse({ action: 'assign_driver', position: { lat: 0, lng: 0 } })
        .success,
    ).toBe(false);
  });

  it('membuang field asing, sehingga aksi tidak bisa menyelundupkan data lain', () => {
    const parsed = simulationActionSchema.parse({
      action: 'move',
      position: { lat: -7.79, lng: 110.36 },
      reason: 'alasan yang tidak relevan',
      driver_id: DRIVER_ID,
    });

    expect(parsed).not.toHaveProperty('reason');
    expect(parsed).not.toHaveProperty('driver_id');
  });

  it('mewajibkan alasan pembatalan yang layak', () => {
    expect(simulationActionSchema.safeParse({ action: 'cancel', reason: 'nope' }).success).toBe(
      false,
    );
    expect(
      simulationActionSchema.safeParse({ action: 'cancel', reason: 'penumpang tidak hadir' })
        .success,
    ).toBe(true);
  });
});

describe('skema permintaan simulasi', () => {
  const VALID = {
    customer_id: CUSTOMER_ID,
    service_type: 'ojek',
    payment_method: 'connectpay',
    pickup: { address: 'Titik jemput simulasi', lat: -7.7956, lng: 110.3695 },
    drop: { address: 'Titik tujuan simulasi', lat: -7.8056, lng: 110.3795 },
  };

  it('menerima permintaan yang lengkap', () => {
    expect(simulationCreateSchema.safeParse(VALID).success).toBe(true);
  });

  it('menerima voucher opsional tetapi menolak voucher yang terlalu pendek', () => {
    expect(simulationCreateSchema.safeParse({ ...VALID, voucher_code: 'HEMAT20' }).success).toBe(
      true,
    );
    expect(simulationCreateSchema.safeParse({ ...VALID, voucher_code: 'AB' }).success).toBe(false);
  });

  it('menolak penumpang tanpa id dan metode bayar yang tidak dikenal', () => {
    expect(simulationCreateSchema.safeParse({ ...VALID, customer_id: 'bukan-uuid' }).success).toBe(
      false,
    );
    expect(simulationCreateSchema.safeParse({ ...VALID, payment_method: 'bitcoin' }).success).toBe(
      false,
    );
  });
});

describe('skema top up dari halaman simulasi', () => {
  it('menerima top up driver dan penumpang', () => {
    expect(
      simulationTopUpSchema.parse({ target: 'driver', id: DRIVER_ID, amount: '100000' }),
    ).toEqual({
      target: 'driver',
      id: DRIVER_ID,
      amount: 100_000,
    });
    expect(
      simulationTopUpSchema.safeParse({ target: 'customer', id: CUSTOMER_ID, amount: 50_000 })
        .success,
    ).toBe(true);
  });

  it('menolak nominal yang tidak masuk akal', () => {
    expect(
      simulationTopUpSchema.safeParse({ target: 'driver', id: DRIVER_ID, amount: 500 }).success,
    ).toBe(false);
    expect(
      simulationTopUpSchema.safeParse({ target: 'driver', id: DRIVER_ID, amount: 1_500.5 }).success,
    ).toBe(false);
  });

  it('menolak target di luar driver/penumpang', () => {
    expect(
      simulationTopUpSchema.safeParse({ target: 'platform', id: ORDER_ID, amount: 10_000 }).success,
    ).toBe(false);
  });
});
