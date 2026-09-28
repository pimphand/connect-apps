import { describe, expect, it } from 'vitest';

import { CANCELLABLE_STATUSES, canTransition, nextStatuses } from '@/types/orders';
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
  ];

  it.each(VALID)('mengizinkan %s -> %s', (from, to) => {
    expect(canTransition(from, to)).toBe(true);
  });

  const INVALID: [OrderStatus, OrderStatus][] = [
    ['pending', 'completed'],
    ['pending', 'trip_started'],
    ['trip_started', 'cancelled'],
    ['completed', 'cancelled'],
    ['cancelled', 'pending'],
    ['completed', 'trip_started'],
  ];

  it.each(INVALID)('menolak %s -> %s', (from, to) => {
    expect(canTransition(from, to)).toBe(false);
  });

  it('hanya mengizinkan pembatalan sebelum perjalanan dimulai', () => {
    expect(CANCELLABLE_STATUSES).toEqual([
      'pending',
      'searching_driver',
      'driver_assigned',
      'driver_arriving',
      'driver_arrived',
    ]);
  });

  it('status akhir tidak punya transisi lanjutan', () => {
    expect(nextStatuses('completed')).toEqual([]);
    expect(nextStatuses('cancelled')).toEqual([]);
  });
});
