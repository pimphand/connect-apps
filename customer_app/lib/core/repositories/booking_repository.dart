import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import '../data/mock_booking_repository.dart';
import '../models/api_models.dart';
import '../models/models.dart';
import '../network/api_client.dart';

/// Satu-satunya pintu ke data pesanan. Fitur bergantung pada interface ini,
/// bukan pada Dio — sehingga versi mock bisa dipakai saat backend tidak tersedia.
abstract class BookingRepository {
  Future<ApiFareEstimate> calculateFare({
    required ApiLocation pickup,
    required ApiLocation drop,
    required String serviceType,
    String? voucherCode,
  });

  Future<ApiOrder> createOrder({
    required ApiLocation pickup,
    required ApiLocation drop,
    required String serviceType,
    required String paymentMethod,
    required String idempotencyKey,
    String? voucherCode,
  });

  Future<ApiOrder> getOrder(String orderId);

  /// Riwayat pesanan penumpang (`GET /api/v1/orders`).
  Future<ApiPage<ApiOrder>> getOrderHistory({
    String? status,
    String? cursor,
    int limit = 20,
  });

  /// Snapshot pelacakan: status, driver, posisi, geometri rute, dan progres ikon motor.
  ///
  /// Dipanggil sekali setiap kanal tersambung, bukan berkala. Panggilan pertama pakai
  /// `includeRoute: true`; panggilan berikutnya cukup `false` (geometri sudah dipegang
  /// klien, dan hanya berubah saat leg-nya berganti).
  Future<ApiOrderTracking> trackOrder(String orderId, {bool includeRoute = true});

  Future<ApiRoute> getOrderRoute(String orderId, {RouteLeg? leg, bool includeRoute = true});

  /// Tukar token akses dengan tiket kanal WebSocket (umur 60 detik).
  Future<ApiChannelTicket> getChannelTicket(String orderId);

  Future<ApiOrder> cancelOrder({
    required String orderId,
    required String reason,
    required String idempotencyKey,
  });

  Future<List<ApiPaymentMethod>> getPaymentMethods();

  Future<List<ApiVoucher>> getAvailableVouchers({int? fare});
}

class HttpBookingRepository implements BookingRepository {
  HttpBookingRepository(this._client);

  final ApiClient _client;

  @override
  Future<ApiFareEstimate> calculateFare({
    required ApiLocation pickup,
    required ApiLocation drop,
    required String serviceType,
    String? voucherCode,
  }) async {
    final json = await _client.postJson(
      '/api/v1/fare/estimate',
      body: {
        'service_type': serviceType,
        'pickup': {'lat': pickup.lat, 'lng': pickup.lng},
        'drop': {'lat': drop.lat, 'lng': drop.lng},
        'voucher_code': ?_nonEmpty(voucherCode),
      },
    );

    return ApiFareEstimate.fromJson(json);
  }

  @override
  Future<ApiOrder> createOrder({
    required ApiLocation pickup,
    required ApiLocation drop,
    required String serviceType,
    required String paymentMethod,
    required String idempotencyKey,
    String? voucherCode,
  }) async {
    final json = await _client.postJson(
      '/api/v1/orders',
      idempotencyKey: idempotencyKey,
      body: {
        'service_type': serviceType,
        'pickup': {'address': pickup.address, 'lat': pickup.lat, 'lng': pickup.lng},
        'drop': {'address': drop.address, 'lat': drop.lat, 'lng': drop.lng},
        'payment_method': paymentMethod,
        'voucher_code': ?_nonEmpty(voucherCode),
      },
    );

    return ApiOrder.fromJson(json);
  }

  @override
  Future<ApiOrder> getOrder(String orderId) async {
    final json = await _client.getJson('/api/v1/orders/$orderId');
    return ApiOrder.fromJson(json);
  }

  @override
  Future<ApiPage<ApiOrder>> getOrderHistory({
    String? status,
    String? cursor,
    int limit = 20,
  }) {
    return _client.getPage<ApiOrder>(
      '/api/v1/orders',
      query: {'status': ?status, 'cursor': ?cursor, 'limit': limit},
      parse: ApiOrder.fromJson,
    );
  }

  @override
  Future<ApiOrderTracking> trackOrder(String orderId, {bool includeRoute = true}) async {
    final json = await _client.getJson(
      '/api/v1/orders/$orderId/track',
      query: {'include_route': includeRoute ? 'true' : 'false'},
    );

    return ApiOrderTracking.fromJson(json);
  }

  @override
  Future<ApiRoute> getOrderRoute(
    String orderId, {
    RouteLeg? leg,
    bool includeRoute = true,
  }) async {
    final json = await _client.getJson(
      '/api/v1/orders/$orderId/route',
      query: {
        if (leg != null) 'leg': routeLegToWire(leg),
        'include_route': includeRoute ? 'true' : 'false',
      },
    );

    return ApiRoute.fromJson({...json['route'] as Map<String, dynamic>});
  }

  @override
  Future<ApiChannelTicket> getChannelTicket(String orderId) async {
    final json = await _client.postJson('/api/v1/orders/$orderId/channel-ticket');
    return ApiChannelTicket.fromJson(json);
  }

  @override
  Future<ApiOrder> cancelOrder({
    required String orderId,
    required String reason,
    required String idempotencyKey,
  }) async {
    final json = await _client.postJson(
      '/api/v1/orders/$orderId/cancel',
      idempotencyKey: idempotencyKey,
      body: {'reason': reason},
    );

    return ApiOrder.fromJson(json);
  }

  @override
  Future<List<ApiPaymentMethod>> getPaymentMethods() {
    return _client.getList<ApiPaymentMethod>(
      '/api/v1/payment-methods',
      parse: ApiPaymentMethod.fromJson,
    );
  }

  @override
  Future<List<ApiVoucher>> getAvailableVouchers({int? fare}) {
    return _client.getList<ApiVoucher>(
      '/api/v1/vouchers/available',
      query: {'fare': ?fare},
      parse: ApiVoucher.fromJson,
    );
  }
}

String? _nonEmpty(String? value) =>
    value == null || value.isEmpty ? null : value;

final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  if (AppConfig.useMockRepository) return MockBookingRepository();
  return HttpBookingRepository(ref.watch(apiClientProvider));
});
