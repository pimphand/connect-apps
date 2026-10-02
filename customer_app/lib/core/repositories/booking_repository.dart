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

  /// Riwayat chat percakapan order ini (`GET /api/v1/orders/{id}/messages`).
  ///
  /// `after` = hanya pesan yang lebih baru dari id itu — inilah penambal celah setelah
  /// kanal tersambung ulang. `cursor` = halaman pesan yang lebih lama (menggulir ke atas).
  /// Panggilan ini **sekaligus menandai** pesan driver sebagai sudah dibaca di server,
  /// jadi panggil saat layar chat dibuka, bukan saat layar pelacakan dibuka.
  Future<ApiPage<ApiChatMessage>> getOrderMessages(
    String orderId, {
    int limit = 50,
    String? after,
    String? cursor,
  });

  /// Mengirim satu pesan (1–500 karakter, dijaga server).
  ///
  /// Bisa gagal dengan `409 CHAT_CLOSED` (perjalanan sudah selesai) atau
  /// `409 ORDER_DRIVER_NOT_ASSIGNED` (belum ada lawan bicara) — keduanya ditampilkan
  /// layar sebagai keadaan, bukan sekadar toast.
  Future<ApiChatMessage> sendOrderMessage(String orderId, String body);

  /// Mengirim satu gambar ke percakapan (multipart/form-data, field `image`).
  ///
  /// Klien mengompres lebih dulu (`core/media/chat_image.dart`) supaya unggahannya kecil,
  /// tetapi yang menentukan format dan ukuran tetap server: ia membaca kepala berkasnya
  /// sendiri, jadi `contentType` di sini tidak pernah dipercaya.
  Future<ApiChatMessage> sendOrderImageMessage(
    String orderId, {
    required List<int> bytes,
    required String filename,
    required String contentType,
  });

  Future<ApiOrder> cancelOrder({
    required String orderId,
    required String reason,
    required String idempotencyKey,
  });

  /// Menilai driver setelah perjalanan selesai (bintang 1–5, `docs/phase3_rating.md`).
  ///
  /// Server menolak dengan `ORDER_NOT_COMPLETED` bila perjalanan belum selesai, dan
  /// `ORDER_ALREADY_RATED` bila order ini sudah dinilai; keduanya ditampilkan layar sebagai
  /// keadaan, bukan masalah jaringan.
  Future<ApiOrderRating> rateOrder({
    required String orderId,
    required int stars,
    String? comment,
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
  Future<ApiPage<ApiChatMessage>> getOrderMessages(
    String orderId, {
    int limit = 50,
    String? after,
    String? cursor,
  }) {
    return _client.getPage<ApiChatMessage>(
      '/api/v1/orders/$orderId/messages',
      query: {'limit': limit, 'after': ?after, 'cursor': ?cursor},
      parse: ApiChatMessage.fromJson,
    );
  }

  @override
  Future<ApiChatMessage> sendOrderMessage(String orderId, String body) async {
    final json = await _client.postJson(
      '/api/v1/orders/$orderId/messages',
      body: {'body': body},
    );

    return ApiChatMessage.fromJson(json);
  }

  @override
  Future<ApiChatMessage> sendOrderImageMessage(
    String orderId, {
    required List<int> bytes,
    required String filename,
    required String contentType,
  }) async {
    final json = await _client.postMultipart(
      '/api/v1/orders/$orderId/messages/image',
      field: 'image',
      bytes: bytes,
      filename: filename,
      contentType: contentType,
    );

    return ApiChatMessage.fromJson(json);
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
  Future<ApiOrderRating> rateOrder({
    required String orderId,
    required int stars,
    String? comment,
  }) async {
    final json = await _client.postJson(
      '/api/v1/orders/$orderId/rating',
      body: {'stars': stars, 'comment': ?_nonEmpty(comment)},
    );

    // Responsnya `{ rating, driver }`; yang dibutuhkan layar hanya penilaiannya (rata-rata
    // driver sudah tampil dari snapshot pelacakan).
    return ApiOrderRating.fromJson(Map<String, dynamic>.from(json['rating'] as Map));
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
