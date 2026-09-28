export const ORDER_STATUSES = [
  'pending',
  'searching_driver',
  'driver_assigned',
  'driver_arriving',
  'driver_arrived',
  'trip_started',
  'completed',
  'cancelled',
] as const;

export type OrderStatus = (typeof ORDER_STATUSES)[number];

export const ACTOR_TYPES = ['customer', 'driver', 'ops', 'admin', 'system'] as const;
export type ActorType = (typeof ACTOR_TYPES)[number];

/**
 * Satu-satunya daftar transisi yang sah. Dipakai fare/order service, validasi API,
 * dan tampilan tombol di dashboard — tidak boleh ada daftar kedua di tempat lain.
 */
const TRANSITIONS: Record<OrderStatus, readonly OrderStatus[]> = {
  pending: ['searching_driver', 'cancelled'],
  searching_driver: ['driver_assigned', 'cancelled'],
  driver_assigned: ['driver_arriving', 'cancelled'],
  driver_arriving: ['driver_arrived', 'cancelled'],
  driver_arrived: ['trip_started', 'cancelled'],
  trip_started: ['completed'],
  completed: [],
  cancelled: [],
};

export const CANCELLABLE_STATUSES: readonly OrderStatus[] = ORDER_STATUSES.filter((status) =>
  TRANSITIONS[status].includes('cancelled'),
);

export function canTransition(from: OrderStatus, to: OrderStatus): boolean {
  return TRANSITIONS[from].includes(to);
}

export function nextStatuses(from: OrderStatus): readonly OrderStatus[] {
  return TRANSITIONS[from];
}

export function isOrderStatus(value: unknown): value is OrderStatus {
  return typeof value === 'string' && (ORDER_STATUSES as readonly string[]).includes(value);
}

export const SERVICE_TYPES = ['ojek', 'motor', 'car'] as const;
export type ServiceType = (typeof SERVICE_TYPES)[number];

export const PAYMENT_METHODS = ['cash', 'connectpay'] as const;
export type PaymentMethodValue = (typeof PAYMENT_METHODS)[number];
