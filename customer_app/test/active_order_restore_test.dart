// Pemulihan order aktif setelah aplikasi dibuka ulang — aturan §37.17 dokumen
// spesifikasi ("Active order harus dapat dipulihkan setelah aplikasi restart").
//
// Regresi yang dijaga: tanpa pemulihan ini, aplikasi membuka beranda seolah penumpang
// tidak sedang memesan padahal server terus menolak order baru (`ACTIVE_ORDER_EXISTS`)
// sampai order berjalan itu selesai — penumpang harus mencari sendiri lewat riwayat.
//
// Yang dikunci di sini:
// 1. sesi dengan order berjalan → aplikasi langsung ke layar yang sesuai
//    (sudah ada driver → pelacakan, belum → pencarian);
// 2. tanpa order berjalan → beranda tetap tampil (tidak ada lompatan);
// 3. pengguna yang sudah membuka layar lain selagi menunggu **tidak** ditarik paksa;
// 4. riwayat gagal dimuat → beranda tetap dipakai, tanpa crash.
//
// Repository/lokasi/kanal realtime di-override supaya test tidak menyentuh jaringan,
// GPS asli, maupun WebSocket sungguhan.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect/app/app.dart';
import 'package:connect/app/router/app_router.dart';
import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/location/location_service.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/network/api_exception.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/core/realtime/ws_realtime_service.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/auth/data/auth_controller.dart';
import 'package:connect/features/driver_tracking/presentation/driver_tracking_screen.dart';
import 'package:connect/features/order/presentation/searching_driver_screen.dart';
import 'package:connect/features/promo/presentation/promo_screen.dart';

const _profile = ApiCustomerProfile(
  id: '11111111-1111-4111-8111-111111111111',
  name: 'Ayu Lestari',
  email: 'ayu@example.com',
  phone: '081234567801',
  status: 'active',
  balance: 90000,
);

ApiOrder _order({required OrderStatus status}) => ApiOrder(
  id: 'order-1',
  code: 'ORD-2026-0001',
  status: status,
  serviceType: 'motor',
  pickup: const ApiLocation(address: 'Jl. Braga No. 5', lat: -6.9147, lng: 107.6098),
  drop: const ApiLocation(address: 'Jl. Merdeka No. 5', lat: -6.9271, lng: 107.6330),
);

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<ApiAuthSession> login({required String email, required String password}) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiCustomerProfile> me() async => _profile;

  @override
  Future<ApiCustomerProfile> updateProfile({required String name, required String phone}) async {
    throw UnimplementedError();
  }

  @override
  Future<void> registerDevice({required String token, required String platform}) async {}

  @override
  Future<void> forgetDevice({required String token}) async {}

  @override
  Future<void> logout() async {}
}

/// Riwayat dengan isi (dan perilaku muat) yang ditentukan test.
class _HistoryRepository extends MockBookingRepository {
  _HistoryRepository(this._items, {this.gate, this.fail = false});

  final List<ApiOrder> _items;

  /// Null = langsung; terisi = jawaban ditahan sampai test membukanya (untuk
  /// mensimulasikan jaringan yang lambat).
  final Completer<void>? gate;

  final bool fail;

  @override
  Future<ApiPage<ApiOrder>> getOrderHistory({
    String? status,
    String? cursor,
    int limit = 20,
  }) async {
    final pending = gate;
    if (pending != null) await pending.future;

    if (fail) {
      throw const ApiException(message: 'Jaringan bermasalah', statusCode: 503);
    }

    return ApiPage<ApiOrder>(items: _items, hasMore: false, nextCursor: null);
  }

  /// Detail order juga diambil dari riwayat — mock bawaan menjawab `driverArriving`
  /// untuk order tak dikenal, dan layar pencarian akan berpindah ke pelacakan hanya
  /// karena status tiruan itu.
  @override
  Future<ApiOrder> getOrder(String orderId) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    for (final order in _items) {
      if (order.id == orderId) return order;
    }
    throw const ApiException(message: 'Order tidak ditemukan', statusCode: 404);
  }

  /// Snapshot pelacakan yang meniru status order di riwayat, bukan tiruan
  /// `driverAssigned` bawaan mock — tanpa ini layar pencarian langsung berpindah
  /// ke pelacakan (layar itu memang dirancang begitu), sehingga test tidak pernah
  /// melihat layar pencarian yang dipulihkan.
  @override
  Future<ApiOrderTracking> trackOrder(String orderId, {bool includeRoute = true}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final matching = _items.where((order) => order.id == orderId);
    final status = matching.isEmpty
        ? OrderStatus.searchingDriver
        : matching.first.status;
    return ApiOrderTracking(orderId: orderId, status: status);
  }
}

/// GPS tidak dipakai beranda (hanya prewarm) — izin ditolak membuatnya berhenti tenang.
class _DeniedLocationService extends LocationService {
  @override
  Future<LocationPoint> getCurrentLocation() async =>
      throw LocationServiceException('Izin lokasi diperlukan');
}

/// Kanal realtime palsu: stream sunyi, tanpa WebSocket sungguhan.
class _FakeRealtime implements RealtimeService {
  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => RealtimeConnectionState.idle;

  @override
  Future<void> subscribeToOrder(String orderId) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {
    await _events.close();
    await _connection.close();
  }
}

Future<void> _pumpApp(WidgetTester tester, BookingRepository repository) async {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
      tokenStoreProvider.overrideWithValue(
        TokenStore(
          const FlutterSecureStorage(),
          accessToken: 'test-access',
          refreshToken: 'test-refresh',
        ),
      ),
      locationServiceProvider.overrideWithValue(_DeniedLocationService()),
      bookingRepositoryProvider.overrideWithValue(repository),
      realtimeServiceFactoryProvider.overrideWithValue(() => _FakeRealtime()),
    ],
  );
  addTearDown(container.dispose);

  await container.read(authControllerProvider.notifier).restore();

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ConnectApp()),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Selesaikan pemuatan snapshot pelacakan (getOrder 250 ms + track 200 ms) & timer lain.
///
/// Pump berdurasi tetap — bukan `pumpAndSettle`: layar pelacakan menggambar denyut
/// motor (`_pulse.repeat()`), animasi tak berujung yang membuat `pumpAndSettle`
/// tidak pernah selesai.
Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Lepas seluruh pohon (termasuk timer pemuatan tile peta) sebelum test berakhir.
Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

/// Lokasi efektif rute teratas — memakai `matches.last`, bukan `uri`: dengan
/// navigasi dorong (push) — Promo, Profil — `uri` masih menunjuk lokasi
/// deklaratif (beranda) padahal layar di atasnya sudah berubah.
String get _location {
  final matches =
      AppRouting.router!.routerDelegate.currentConfiguration.matches;
  return matches.isEmpty ? '' : matches.last.matchedLocation;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  testWidgets('order berjalan dengan driver → aplikasi langsung ke pelacakan', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      _HistoryRepository([_order(status: OrderStatus.driverAssigned)]),
    );
    await _drain(tester);

    expect(_location, '/order/order-1/driver');
    expect(find.byType(DriverTrackingScreen), findsOneWidget);

    await _disposeApp(tester);
  });

  testWidgets('order yang masih mencari driver → layar pencarian, bukan pelacakan', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      _HistoryRepository([_order(status: OrderStatus.searchingDriver)]),
    );
    await _drain(tester);

    expect(_location, '/order/order-1/searching');
    expect(find.byType(SearchingDriverScreen), findsOneWidget);

    await _disposeApp(tester);
  });

  testWidgets('tanpa order berjalan aplikasi tetap di beranda', (tester) async {
    await _pumpApp(
      tester,
      _HistoryRepository([
        _order(status: OrderStatus.completed),
        _order(status: OrderStatus.cancelled),
      ]),
    );
    await tester.pumpAndSettle();

    expect(_location, '/home');
    expect(
      find.textContaining('Ayu Lestari', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(DriverTrackingScreen), findsNothing);

    await _disposeApp(tester);
  });

  testWidgets('pengguna yang sudah membuka layar lain tidak ditarik ke pelacakan', (
    tester,
  ) async {
    final gate = Completer<void>();
    await _pumpApp(
      tester,
      _HistoryRepository([_order(status: OrderStatus.driverAssigned)], gate: gate),
    );
    await tester.pumpAndSettle();

    // Jawaban riwayat belum tiba; pengguna membuka layar Promo lebih dulu.
    // Promo kini layar penuh di luar shell (bukan tab) — yang ditekan adalah
    // pintasan grid beranda.
    await tester.ensureVisible(find.text('Promo'));
    await tester.pump();
    await tester.tap(find.text('Promo'));
    await tester.pumpAndSettle();
    expect(find.byType(PromoScreen).hitTestable(), findsOneWidget);

    // Jawaban tiba sekarang — tapi pengguna sudah memilih layarnya sendiri.
    gate.complete();
    await tester.pumpAndSettle();

    expect(_location, '/promo');
    expect(find.byType(DriverTrackingScreen), findsNothing);

    await _disposeApp(tester);
  });

  testWidgets('riwayat gagal dimuat → beranda tetap dipakai tanpa crash', (
    tester,
  ) async {
    await _pumpApp(tester, _HistoryRepository(const [], fail: true));
    await tester.pumpAndSettle();

    expect(_location, '/home');
    expect(
      find.textContaining('Ayu Lestari', findRichText: true),
      findsOneWidget,
    );

    await _disposeApp(tester);
  });
}
