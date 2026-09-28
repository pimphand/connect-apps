import '../../core/models/models.dart';

/// Abstraction over the booking / order backend.
/// Features depend on this interface, never on a concrete HTTP client.
abstract class BookingRepository {
  Future<FareEstimate> calculateFare({
    required LocationPoint pickup,
    required LocationPoint destination,
    required String serviceId,
    required String paymentMethodId,
  });

  Future<Order> createOrder({
    required LocationPoint pickup,
    required LocationPoint destination,
    required String serviceId,
    required String paymentMethodId,
    String? voucherId,
  });

  Future<Order> getOrder(String orderId);

  Future<void> cancelOrder({
    required String orderId,
    required String reason,
    String? note,
  });

  Future<List<Order>> getOrderHistory();

  Future<List<PaymentMethod>> getPaymentMethods();

  Future<List<Voucher>> getAvailableVouchers();
}
