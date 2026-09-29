import { describe, expect, it } from 'vitest';

import { CANCELLABLE_STATUSES, STAFF_CANCELLABLE_STATUSES, canTransition, nextStatuses } from '@/types/orders';
import type { OrderStatus } from '@/types/orders';

describe('transisi status order', () => {
  const VALID: [OrderStatus, OrderStatus][] = [
    ['pending', 'searching_driver'],
    ['pending', 'cancelled'],
    ['searching_driver', 'driver_assigned'],
    ['driver_assigned', 'driver_arriving'],
    ['driver_arriving', 'driver_arrived'],
    ['driver_arrived', 'trip_started'],
    ['trip_started', 'completed'],
    // Perjalanan yang sedang berjalan boleh dihentikan — tapi hanya oleh staf
    // (lihat STAFF_CANCELLABLE_STATUSES); penumpang tetap tidak boleh.
    ['trip_started', 'cancelled'],
  ];

  it.each(VALID)('mengizinkan %s -> %s', (from, to) => {
    expect(canTransition(from, to)).toBe(true);
  });

  const INVALID: [OrderStatus, OrderStatus][] = [
    ['pending', 'completed'],
    ['pending', 'trip_started'],
    ['completed', 'cancelled'],
    ['cancelled', 'pending'],
    ['completed', 'trip_started'],
    ['cancelled', 'cancelled'],
  ];

  it.each(INVALID)('menolak %s -> %s', (from, to) => {
    expect(canTransition(from, to)).toBe(false);
  });

  it('penumpang hanya boleh membatalkan sebelum perjalanan dimulai', () => {
    expect(CANCELLABLE_STATUSES).toEqual([
      'pending',
      'searching_driver',
      'driver_assigned',
      'driver_arriving',
      'driver_arrived',
    ]);
    expect(CANCELLABLE_STATUSES).not.toContain('trip_started');
  });

  it('staf boleh membatalkan sampai perjalanan sedang berjalan', () => {
    expect(STAFF_CANCELLABLE_STATUSES).toEqual([
      'pending',
      'searching_driver',
      'driver_assigned',
      'driver_arriving',
      'driver_arrived',
      'trip_started',
    ]);

    // Hanya dua status akhir yang tidak bisa dibatalkan lagi.
    expect(STAFF_CANCELLABLE_STATUSES).not.toContain('completed');
    expect(STAFF_CANCELLABLE_STATUSES).not.toContain('cancelled');
  });

  it('status akhir tidak punya transisi lanjutan', () => {
    expect(nextStatuses('completed')).toEqual([]);
    expect(nextStatuses('cancelled')).toEqual([]);
  });

  it('perjalanan berjalan hanya bisa lanjut ke selesai atau dibatalkan', () => {
    expect(nextStatuses('trip_started')).toEqual(['completed', 'cancelled']);
  });
});
