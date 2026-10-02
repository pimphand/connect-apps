import 'dart:convert';
import 'dart:math' as math;

import '../models/api_models.dart';
import '../models/models.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../repositories/booking_repository.dart';
import 'mock_auth_repository.dart';

/// Repository tiruan untuk mode offline (`USE_MOCK_REPOSITORY=true`).
///
/// Mengikuti aturan yang sama dengan backend supaya angka yang muncul di layar
/// masuk akal: tarif = max(dasar + jarak, minimum) + biaya platform − diskon,
/// dan rute bergerak sepanjang garis lurus sebagai pengganti geometri OSRM.
class MockBookingRepository implements BookingRepository {
  static const _rules = <String, ({int base, int perKm, int min, int platform})>{
    'ojek': (base: 5000, perKm: 2500, min: 8000, platform: 1000),
    'motor': (base: 6000, perKm: 3000, min: 10000, platform: 1500),
    'car': (base: 10000, perKm: 5000, min: 15000, platform: 2000),
  };

  static const _start = ApiRoutePoint(lat: -6.9175, lng: 107.6191);
  static const _end = ApiRoutePoint(lat: -6.9271, lng: 107.6330);

  final _orders = <String, ApiOrder>{};
  final _ratings = <String, ApiOrderRating>{};
  final _createdAt = <String, DateTime>{};
  final _messages = <String, List<ApiChatMessage>>{};
  int _sequence = 100;
  int _messageSequence = 0;

  @override
  Future<ApiFareEstimate> calculateFare({
    required ApiLocation pickup,
    required ApiLocation drop,
    required String serviceType,
    String? voucherCode,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final rules = _rules[serviceType] ?? _rules['ojek']!;
    final distance = _distanceMeters(
      pickup.lat,
      pickup.lng,
      drop.lat,
      drop.lng,
    );
    final distanceFare = (rules.perKm / 1000 * distance).round();
    final base = rules.base + distanceFare;
    final subtotal = base < rules.min ? rules.min : base;
    final discount = voucherCode == null ? 0 : 3000;

    return ApiFareEstimate(
      baseFare: rules.base,
      distanceFare: distanceFare,
      subtotal: subtotal,
      platformFee: rules.platform,
      discount: discount,
      total: subtotal + rules.platform - discount,
      serviceType: serviceType,
      distanceMeters: distance,
      voucherCode: voucherCode,
    );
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
    await Future<void>.delayed(const Duration(milliseconds: 700));

    final estimate = await calculateFare(
      pickup: pickup,
      drop: drop,
      serviceType: serviceType,
      voucherCode: voucherCode,
    );

    _sequence++;
    final id = 'mock-order-$_sequence';

    final order = ApiOrder(
      id: id,
      code: 'ORD-${DateTime.now().year}-${_sequence.toString().padLeft(4, '0')}',
      status: OrderStatus.searchingDriver,
      serviceType: serviceType,
      customer: ApiParty(
        id: MockAuthRepository.defaultUser.id,
        name: MockAuthRepository.defaultUser.name,
      ),
      pickup: pickup,
      drop: drop,
      distanceMeters: estimate.distanceMeters,
      fare: estimate.subtotal,
      discount: estimate.discount,
      total: estimate.total,
      voucherCode: voucherCode,
      paymentMethod: paymentMethod,
      allowedNextStatuses: const [OrderStatus.driverAssigned, OrderStatus.cancelled],
      canCancel: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _orders[id] = order;
    _createdAt[id] = DateTime.now();

    return order;
  }

  @override
  Future<ApiOrder> getOrder(String orderId) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return _orders[orderId] ?? _fallbackOrder(orderId);
  }

  @override
  Future<ApiOrderRating> rateOrder({
    required String orderId,
    required int stars,
    String? comment,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final order = _orders[orderId] ?? _fallbackOrder(orderId);
    // Aturan yang sama dengan server supaya mode offline tidak mengajari perilaku yang salah.
    if (order.status != OrderStatus.completed) {
      throw const ApiException(
        message: 'Penilaian hanya bisa diberikan setelah perjalanan selesai.',
        code: 'ORDER_NOT_COMPLETED',
        statusCode: 422,
      );
    }
    if (_ratings.containsKey(orderId)) {
      throw const ApiException(
        message: 'Order ini sudah dinilai.',
        code: 'ORDER_ALREADY_RATED',
        statusCode: 409,
      );
    }

    final rating = ApiOrderRating(
      orderId: orderId,
      stars: stars,
      comment: comment,
      createdAt: DateTime.now(),
    );
    _ratings[orderId] = rating;
    return rating;
  }

  @override
  Future<ApiPage<ApiOrder>> getOrderHistory({
    String? status,
    String? cursor,
    int limit = 20,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final items = _orders.values.toList().reversed.toList();
    return ApiPage<ApiOrder>(items: items, hasMore: false, nextCursor: null);
  }

  @override
  Future<ApiOrderTracking> trackOrder(String orderId, {bool includeRoute = true}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final elapsed = DateTime.now().difference(_createdAt[orderId] ?? DateTime.now());
    final ratio = (elapsed.inSeconds / 60).clamp(0.0, 1.0);
    final status = ratio >= 1
        ? OrderStatus.tripStarted
        : ratio > 0.05
        ? OrderStatus.driverArriving
        : OrderStatus.driverAssigned;

    final position = _lerp(_start, _end, ratio);

    return ApiOrderTracking(
      orderId: orderId,
      status: status,
      driver: _demoDriver,
      driverLocation: ApiDriverLocation(
        lat: position.lat,
        lng: position.lng,
        updatedAt: DateTime.now(),
      ),
      route: _route(orderId, status, includeRoute: includeRoute),
      progress: ApiRouteProgress(
        index: (ratio * 30).round(),
        snapped: position,
        traveledMeters: (2400 * ratio).round(),
        remainingMeters: (2400 * (1 - ratio)).round(),
        ratio: ratio,
        bearingDegrees: 42,
        etaSeconds: (480 * (1 - ratio)).round(),
      ),
      channel: const ApiChannelInfo(
        path: '/api/v1/orders/mock/channel',
        ticketPath: '/api/v1/orders/mock/channel-ticket',
      ),
    );
  }

  @override
  Future<ApiRoute> getOrderRoute(
    String orderId, {
    RouteLeg? leg,
    bool includeRoute = true,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return _route(
      orderId,
      _orders[orderId]?.status ?? OrderStatus.driverArriving,
      leg: leg,
      includeRoute: includeRoute,
    );
  }

  @override
  Future<ApiChannelTicket> getChannelTicket(String orderId) async {
    // Dipakai hanya kalau mode mock digabung dengan kanal sungguhan; di mode mock
    // murni, MockRealtimeService yang aktif.
    throw UnimplementedError('Kanal realtime tidak tersedia di mode mock');
  }

  @override
  Future<ApiPage<ApiChatMessage>> getOrderMessages(
    String orderId, {
    int limit = 50,
    String? after,
    String? cursor,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));

    final all = _messagesFor(orderId);
    // Meniru `?after=<id>`: hanya pesan yang lebih baru dari id yang dikirim klien.
    final items = after == null
        ? all
        : all.skipWhile((message) => message.id != after).skip(1).toList(growable: false);

    return ApiPage<ApiChatMessage>(items: items, hasMore: false, nextCursor: null);
  }

  @override
  Future<ApiChatMessage> sendOrderMessage(String orderId, String body) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));

    final message = ApiChatMessage(
      id: 'mock-message-${++_messageSequence}',
      orderId: orderId,
      senderRole: ChatSenderRole.customer,
      senderId: MockAuthRepository.defaultUser.id,
      senderName: MockAuthRepository.defaultUser.name,
      body: body,
      createdAt: DateTime.now(),
    );

    _messagesFor(orderId).add(message);
    return message;
  }

  /// Gambar tiruan dibawa sebagai `data:` URI, bukan URL.
  ///
  /// Mode mock berjalan tanpa server, jadi tidak ada tempat untuk menyimpan berkasnya.
  /// `data:` URI membuat gambar hasil pilihan pengguna tetap tampil (dan tetap ada setelah
  /// daftar dimuat ulang) tanpa menambah penyimpanan tiruan yang harus dijaga selaras
  /// dengan perilaku server.
  @override
  Future<ApiChatMessage> sendOrderImageMessage(
    String orderId, {
    required List<int> bytes,
    required String filename,
    required String contentType,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final message = ApiChatMessage(
      id: 'mock-message-${++_messageSequence}',
      orderId: orderId,
      senderRole: ChatSenderRole.customer,
      senderId: MockAuthRepository.defaultUser.id,
      senderName: MockAuthRepository.defaultUser.name,
      body: '',
      image: ApiChatImage(
        url: 'data:$contentType;base64,${base64Encode(bytes)}',
        mime: contentType,
        bytes: bytes.length,
      ),
      createdAt: DateTime.now(),
    );

    _messagesFor(orderId).add(message);
    return message;
  }

  /// Percakapan tiruan per order; pesan pembuka dari driver supaya mode mock tidak
  /// menampilkan layar kosong.
  List<ApiChatMessage> _messagesFor(String orderId) => _messages.putIfAbsent(
    orderId,
    () => [
      ApiChatMessage(
        id: 'mock-message-${++_messageSequence}',
        orderId: orderId,
        senderRole: ChatSenderRole.driver,
        senderId: 'mock-driver-1',
        senderName: 'Budi Santoso',
        body: 'Selamat siang, saya sudah di depan titik jemput ya.',
        createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
      ),
    ],
  );

  @override
  Future<ApiOrder> cancelOrder({
    required String orderId,
    required String reason,
    required String idempotencyKey,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final order = _orders[orderId] ?? _fallbackOrder(orderId);
    final cancelled = order.copyWith(
      status: OrderStatus.cancelled,
      cancel: ApiCancelInfo(reason: reason, by: 'customer', at: DateTime.now()),
      canCancel: false,
      allowedNextStatuses: const [],
    );

    _orders[orderId] = cancelled;
    return cancelled;
  }

  @override
  Future<List<ApiPaymentMethod>> getPaymentMethods() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));

    return const [
      ApiPaymentMethod(
        id: 'cash',
        name: 'Tunai',
        description: 'Bayar langsung ke driver dengan uang tunai.',
        available: true,
      ),
      ApiPaymentMethod(
        id: 'connectpay',
        name: 'ConnectPay',
        description: 'Saldo ConnectPay dipotong saat perjalanan selesai.',
        balance: 90000,
        available: true,
      ),
    ];
  }

  @override
  Future<List<ApiVoucher>> getAvailableVouchers({int? fare}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));

    return const [
      ApiVoucher(
        id: 'mock-voucher-1',
        code: 'HEMAT3K',
        description: 'Potongan Rp 3.000 tanpa minimum transaksi',
        type: 'fixed',
        value: 3000,
        minFare: 0,
        quota: 100,
        discount: 3000,
      ),
    ];
  }

  ApiRoute _route(
    String orderId,
    OrderStatus status, {
    RouteLeg? leg,
    bool includeRoute = true,
  }) {
    final points = List.generate(
      25,
      (index) => _lerp(_start, _end, index / 24),
      growable: false,
    );

    return ApiRoute(
      orderId: orderId,
      status: status,
      leg: leg ?? (status == OrderStatus.tripStarted ? RouteLeg.trip : RouteLeg.pickup),
      label: 'Menuju titik jemput',
      provider: RouteProvider.fallback,
      origin: _start,
      destination: _end,
      distanceMeters: 2400,
      durationSeconds: 480,
      computedAt: DateTime.now(),
      cached: false,
      points: includeRoute ? points : null,
      geometry: includeRoute
          ? ApiRouteGeometry(
              coordinates: points.map((p) => [p.lng, p.lat]).toList(growable: false),
            )
          : null,
    );
  }

  ApiOrder _fallbackOrder(String orderId) => ApiOrder(
    id: orderId,
    code: orderId,
    status: OrderStatus.driverArriving,
    serviceType: 'ojek',
    pickup: const ApiLocation(address: 'RS Agung, Bandung', lat: -6.9175, lng: 107.6191),
    drop: const ApiLocation(address: 'Gedung Prima, Bandung', lat: -6.9271, lng: 107.6330),
    distanceMeters: 2400,
    fare: 11000,
    total: 12500,
    paymentMethod: 'cash',
    canCancel: true,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  static ApiDriverSummary get _demoDriver => const ApiDriverSummary(
    id: 'mock-driver-1',
    name: 'Budi Santoso',
    phone: '081298765401',
    vehicleType: 'motor',
    plateNumber: 'D 1234 ABC',
    status: 'busy',
    isOnline: true,
  );
}

ApiRoutePoint _lerp(ApiRoutePoint from, ApiRoutePoint to, double t) =>
    ApiRoutePoint(lat: from.lat + (to.lat - from.lat) * t, lng: from.lng + (to.lng - from.lng) * t);

int _distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  const earthRadius = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.pow(math.sin(dLon / 2), 2) *
          math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180);

  return (2 * earthRadius * math.asin(math.sqrt(a))).round();
}
