import '../models/models.dart';
import '../repositories/booking_repository.dart';

/// Development-only mock repository. Swap with the HTTP-backed
/// implementation in production by editing [bookingRepositoryProvider].
class MockBookingRepository implements BookingRepository {
  static const _baseFarePerKm = 5000; // Rp

  int _orderSeq = 0;
  static const _mockOrders = <Order>[];

  @override
  Future<FareEstimate> calculateFare({
    required LocationPoint pickup,
    required LocationPoint destination,
    required String serviceId,
    required String paymentMethodId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final distanceMeters = _estimateDistance(pickup, destination);
    final km = distanceMeters / 1000;
    final baseFare = (_baseFarePerKm * km).round().clamp(8000, 250000);
    final discount = 0;

    return FareEstimate(
      serviceId: serviceId,
      distanceMeters: distanceMeters,
      durationSeconds: (km / 30 * 3600).round(),
      baseFare: baseFare,
      discount: discount,
      totalFare: baseFare - discount,
    );
  }

  @override
  Future<Order> createOrder({
    required LocationPoint pickup,
    required LocationPoint destination,
    required String serviceId,
    required String paymentMethodId,
    String? voucherId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));

    _orderSeq++;
    final orderId = 'ORD-${DateTime.now().year}-${_pad(_orderSeq)}';

    return Order(
      id: orderId,
      status: OrderStatus.searchingDriver,
      pickup: pickup,
      destination: destination,
      fare: await calculateFare(
        pickup: pickup,
        destination: destination,
        serviceId: serviceId,
        paymentMethodId: paymentMethodId,
      ),
      paymentMethod: PaymentMethod(
        id: paymentMethodId,
        name: paymentMethodId == 'cash' ? 'Tunai' : 'Saldo',
        available: true,
      ),
    );
  }

  @override
  Future<Order> getOrder(String orderId) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final match = _mockOrders.where((o) => o.id == orderId).take(1);
    if (match.isEmpty) {
      throw StateError('Order $orderId tidak ditemukan');
    }
    return match.first;
  }

  @override
  Future<void> cancelOrder({
    required String orderId,
    required String reason,
    String? note,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  @override
  Future<List<Order>> getOrderHistory() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return _mockOrders;
  }

  @override
  Future<List<PaymentMethod>> getPaymentMethods() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return const [
      PaymentMethod(id: 'cash', name: 'Tunai', available: true),
      PaymentMethod(id: 'connectpay', name: 'Saldo', available: true),
    ];
  }

  @override
  Future<List<Voucher>> getAvailableVouchers() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return const [
      Voucher(
        id: 'VCH-001',
        code: 'HEMAT10',
        description: 'Diskon Rp 3.000 minimal transaksi Rp 15.000',
        discount: 3000,
        available: true,
        minTransaction: 15000,
      ),
      Voucher(
        id: 'VCH-002',
        code: 'BARU5K',
        description: 'Diskon Rp 5.000 untuk pengguna baru',
        discount: 5000,
        available: true,
      ),
    ];
  }
}

Future<void> mockSaveOrder(Order order) async {
  MockBookingRepository._mockOrders.insert(0, order);
}

int _estimateDistance(LocationPoint a, LocationPoint b) {
  const kmPerDegree = 111.32;
  final dLat = (a.latitude - b.latitude).abs() * kmPerDegree * 1000;
  final dLon = (a.longitude - b.longitude).abs() * kmPerDegree * 1000;
  return (dLat + dLon).round();
}

String _pad(int n) => n.toString().padLeft(4, '0');
