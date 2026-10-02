// Di halaman order (motor/mobil), penumpang yang masih punya pesanan berjalan harus
// langsung ditawari jalan menuju pesanan itu — bukan baru tahu setelah menekan
// "Pesan sekarang" dan ditolak server dengan `ACTIVE_ORDER_EXISTS`.
//
// Yang dikunci di sini:
// 1. order berjalan → banner + tombol tampil,
// 2. tombol mengarah ke pesanan yang sedang berlangsung (layar pelacakan),
// 3. riwayat kosong/selesai → tidak ada banner.
//
// Repository/peta/lokasi di-override supaya test tidak menyentuh jaringan atau plugin.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/location/location_service.dart';
import 'package:connect/core/maps/map_service.dart';
import 'package:connect/core/maps/map_types.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/booking/presentation/booking_screen.dart';

ApiOrder _order({required OrderStatus status}) => ApiOrder(
  id: 'order-1',
  code: 'ORD-2026-0001',
  status: status,
  serviceType: 'motor',
  pickup: const ApiLocation(address: 'Jl. Braga No. 5', lat: -6.9147, lng: 107.6098),
  drop: const ApiLocation(address: 'Jl. Merdeka No. 5', lat: -6.9271, lng: 107.6330),
);

/// Riwayat dengan isi yang ditentukan test.
class _HistoryRepository extends MockBookingRepository {
  _HistoryRepository(this._items);

  final List<ApiOrder> _items;

  @override
  Future<ApiPage<ApiOrder>> getOrderHistory({
    String? status,
    String? cursor,
    int limit = 20,
  }) async => ApiPage<ApiOrder>(items: _items, hasMore: false, nextCursor: null);
}

class _FixedLocationService extends LocationService {
  @override
  Future<LocationPoint> getCurrentLocation() async => const LocationPoint(
    latitude: -6.9175,
    longitude: 107.6191,
    address: 'Lokasi saat ini',
  );
}

class _FixedMapService implements MapService {
  @override
  Future<LocationResult> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async => LocationResult(
    latitude: latitude,
    longitude: longitude,
    address: 'Jl. Asia Afrika No. 1',
    label: 'Cikawao, Bandung',
  );

  @override
  Future<List<LocationResult>> search(String query) async => const [];

  @override
  Future<LocationResult> searchLocation(String query) async =>
      throw const MapServiceException('tidak dipakai');

  @override
  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  }) async => RouteResult(
    distanceMeters: 2400,
    durationSeconds: 480,
    points: [
      MapPoint(latitude: origin.latitude, longitude: origin.longitude),
      MapPoint(latitude: destination.latitude, longitude: destination.longitude),
    ],
  );
}

Future<GoRouter> _pumpBooking(
  WidgetTester tester,
  BookingRepository repository,
) async {
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(repository),
      mapServiceProvider.overrideWithValue(_FixedMapService()),
      locationServiceProvider.overrideWithValue(_FixedLocationService()),
    ],
  );
  addTearDown(container.dispose);

  final router = GoRouter(
    initialLocation: '/booking',
    routes: [
      GoRoute(
        path: '/booking',
        builder: (context, state) => const BookingScreen(serviceType: 'motor'),
      ),
      GoRoute(
        path: '/order/:orderId/driver',
        builder: (context, state) =>
            Scaffold(body: Text('TRACKING ${state.pathParameters['orderId']}')),
      ),
      GoRoute(
        path: '/order/:orderId/searching',
        builder: (context, state) =>
            Scaffold(body: Text('SEARCHING ${state.pathParameters['orderId']}')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return router;
}

void main() {
  testWidgets('order berjalan → tombol menuju pesanan itu tampil dan bisa ditekan', (
    tester,
  ) async {
    await _pumpBooking(
      tester,
      _HistoryRepository([_order(status: OrderStatus.driverAssigned)]),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Masih ada pesanan berjalan'), findsOneWidget);
    expect(find.text('Lihat pesanan berjalan'), findsOneWidget);

    await tester.tap(find.text('Lihat pesanan berjalan'));
    await tester.pumpAndSettle();

    expect(find.text('TRACKING order-1'), findsOneWidget);
  });

  testWidgets('order yang masih mencari driver dibuka di layar pencarian', (
    tester,
  ) async {
    await _pumpBooking(
      tester,
      _HistoryRepository([_order(status: OrderStatus.searchingDriver)]),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Lihat pesanan berjalan'));
    await tester.pumpAndSettle();

    expect(find.text('SEARCHING order-1'), findsOneWidget);
  });

  testWidgets('tidak ada order berjalan → tidak ada banner', (tester) async {
    await _pumpBooking(tester, _HistoryRepository(const []));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Masih ada pesanan berjalan'), findsNothing);
    expect(find.text('Lihat pesanan berjalan'), findsNothing);
  });

  testWidgets('order yang sudah selesai tidak dianggap berjalan', (tester) async {
    await _pumpBooking(
      tester,
      _HistoryRepository([
        _order(status: OrderStatus.completed),
        _order(status: OrderStatus.cancelled),
      ]),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Masih ada pesanan berjalan'), findsNothing);
  });
}
