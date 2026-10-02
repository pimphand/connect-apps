import { describe, expect, it } from 'vitest';

import { toOrderDTO, type OrderRow } from '@/server/dto';
import type { OrderStatus } from '@/types/orders';

const NOW = new Date('2026-09-29T04:00:00.000Z');

function orderRow(overrides: Partial<OrderRow> = {}): OrderRow {
  return {
    id: '11111111-1111-4111-8111-111111111111',
    code: 'ORD-2026-0001',
    customerId: '22222222-2222-4222-8222-222222222222',
    driverId: null,
    serviceType: 'ojek',
    status: 'pending',
    pickupAddress: 'RS Agung, Bandung',
    pickupLat: -6.9175,
    pickupLng: 107.6191,
    dropAddress: 'Gedung Prima, Bandung',
    dropLat: -6.9271,
    dropLng: 107.633,
    distanceMeters: 1869,
    fare: 20_000,
    discount: 0,
    total: 20_000,
    voucherId: null,
    paymentMethod: 'cash',
    pickupRoute: null,
    dropRoute: null,
    paymentUrl: null,
    cancelReason: null,
    cancelledBy: null,
    cancelledAt: null,
    createdAt: NOW,
    updatedAt: NOW,
    ...overrides,
  };
}

const REFS = { customer: null, driver: null, voucherCode: null };

function dtoFor(status: OrderStatus) {
  return toOrderDTO(orderRow({ status }), REFS);
}

describe('DTO order: siapa yang boleh membatalkan', () => {
  it('menandai order sebelum perjalanan bisa dibatalkan penumpang dan staf', () => {
    for (const status of ['pending', 'searching_driver', 'driver_assigned', 'driver_arriving', 'driver_arrived'] as const) {
      const dto = dtoFor(status);
      expect(dto.can_cancel).toBe(true);
      expect(dto.can_cancel_staff).toBe(true);
    }
  });

  /**
   * Inti perubahan: perjalanan yang sedang berjalan hanya boleh dihentikan staf.
   * `can_cancel` tetap false supaya tombol "Batalkan" tidak muncul di aplikasi
   * penumpang untuk order yang sudah jalan.
   */
  it('hanya mengizinkan staf membatalkan order yang sedang berjalan', () => {
    const dto = dtoFor('trip_started');

    expect(dto.can_cancel).toBe(false);
    expect(dto.can_cancel_staff).toBe(true);
    expect(dto.allowed_next_statuses).toEqual(['completed', 'cancelled']);
  });

  it('tidak mengizinkan siapa pun membatalkan order yang sudah selesai', () => {
    for (const status of ['completed', 'cancelled'] as const) {
      const dto = dtoFor(status);
      expect(dto.can_cancel).toBe(false);
      expect(dto.can_cancel_staff).toBe(false);
    }
  });
});
