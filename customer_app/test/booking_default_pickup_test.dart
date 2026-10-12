// Titik jemput default = lokasi penumpang saat ini (perilaku seperti Gojek/Grab).
//
// Tiga hal yang dikunci di sini:
// 1. layar booking mengisi titik jemput dari GPS + reverse geocode saat dibuka,
// 2. izin lokasi ditolak → pesan jelas, layar tetap bisa dipakai manual,
// 3. tujuan tersimpan + lokasi saat ini langsung menghasilkan estimasi tarif
//    (urutan antara `loadOptions` dan perhitungan tarif tidak boleh saling
//    menimpa status).
//
// Repository/peta/lokasi di-override supaya test tidak menyentuh jaringan,
// GPS asli, atau plugin platform.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/location/location_service.dart';
import 'package:connect/core/maps/map_markers.dart';
import 'package:connect/core/maps/map_service.dart';
import 'package:connect/core/maps/map_types.dart';
import 'package:connect/core/theme/app_icons.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/booking/data/booking_data.dart';
import 'package:connect/features/booking/presentation/booking_screen.dart';

const _devicePoint = LocationPoint(
  latitude: -6.9175,
  longitude: 107.6191,
  address: 'Lokasi saat ini',
);

class _FakeLocationService extends LocationService {
  _FakeLocationService({this.delay = Duration.zero});

  /// Jeda pembacaan GPS — dipakai untuk menguji lokasi yang tiba *setelah*
  /// pengguna memilih titik jemput sendiri.
  final Duration delay;

  int calls = 0;

  @override
  Future<LocationPoint> getCurrentLocation() async {
    calls++;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return _devicePoint;
  }
}

class _DeniedLocationService extends LocationService {
  @override
  Future<LocationPoint> getCurrentLocation() async =>
      throw LocationServiceException('Izin lokasi diperlukan');
}

/// Peta palsu: reverse geocode untuk lokasi perangkat, search untuk pilihan manual.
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
  Future<List<LocationResult>> search(String query) async => const [
    LocationResult(
      latitude: -6.9147,
      longitude: 107.6098,
      address: 'Jl. Braga No. 5',
      label: 'Braga, Bandung',
    ),
  ];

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

Future<ProviderContainer> _pumpBooking(
  WidgetTester tester, {
  LocationService? location,
  ApiLocation? destination,
}) async {
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
      mapServiceProvider.overrideWithValue(_FixedMapService()),
      locationServiceProvider.overrideWithValue(location ?? _FakeLocationService()),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: BookingScreen(serviceType: 'ojek', initialDestination: destination),
      ),
    ),
  );

  // `initState` menunggu frame pertama, lalu membaca lokasi perangkat.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));

  return container;
}

/// Menuntaskan permintaan tiruan yang masih berjalan supaya tidak ada timer
/// menggantung saat test berakhir.
Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 1));

void main() {
  testWidgets('titik jemput terisi dari lokasi saat ini saat layar dibuka', (tester) async {
    final container = await _pumpBooking(tester);

    final pickup = container.read(bookingProvider).pickup;
    expect(pickup, isNotNull);
    expect(pickup!.lat, closeTo(_devicePoint.latitude, 1e-6));
    expect(pickup.lng, closeTo(_devicePoint.longitude, 1e-6));
    expect(pickup.address, 'Jl. Asia Afrika No. 1');

    // Alamatnya tampil di kartu titik jemput (bukan lagi placeholder).
    expect(find.text('Jl. Asia Afrika No. 1'), findsOneWidget);
    expect(find.text('Tentukan titik jemput'), findsNothing);

    await _drain(tester);
  });

  testWidgets('izin lokasi ditolak → pesan muncul dan pemilihan manual tetap bisa', (
    tester,
  ) async {
    final container = await _pumpBooking(tester, location: _DeniedLocationService());

    expect(container.read(bookingProvider).pickup, isNull);
    expect(find.textContaining('Izin lokasi diperlukan'), findsOneWidget);

    // Placeholder tetap ada → pengguna bisa memilih lewat pencarian/peta.
    expect(find.text('Tentukan titik jemput'), findsOneWidget);

    await _drain(tester);
  });

  testWidgets('tujuan tersimpan + lokasi saat ini langsung menghitung tarif', (tester) async {
    final container = await _pumpBooking(
      tester,
      destination: const ApiLocation(
        address: 'Kantor, Jl. Merdeka No. 5',
        lat: -6.9271,
        lng: 107.6330,
      ),
    );

    // Estimasi tarif + pratinjau rute berjalan berurutan.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final state = container.read(bookingProvider);
    expect(state.pickup, isNotNull);
    expect(state.estimate, isNotNull);
    expect(
      state.canOrder,
      isTrue,
      reason: 'opsi pembayaran yang lambat tidak boleh mereset status tarif',
    );

    expect(find.text('Pesan sekarang'), findsOneWidget);

    await _drain(tester);
  });

  testWidgets('titik tujuan aktif tampil sebagai pin tengah ber-ikon pin tujuan', (
    tester,
  ) async {
    await _pumpBooking(
      tester,
      destination: const ApiLocation(
        address: 'Kantor, Jl. Merdeka No. 5',
        lat: -6.9271,
        lng: 107.6330,
      ),
    );

    // GPS mengisi titik jemput → target pindah ke tujuan.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final pin = find.byType(CenterPinMarker);
    expect(
      pin,
      findsOneWidget,
      reason: 'tujuan yang sedang diedit diwakili pin di tengah layar',
    );
    expect(
      find.descendant(of: pin, matching: find.byIcon(AppIcons.locationPin)),
      findsOneWidget,
      reason: 'pin tujuan memakai ikon pin tujuan, bukan ikon orang',
    );

    // Titik jemput tetap penanda statisnya; tujuan tidak berdua (statis + pin).
    expect(find.byType(PickupMarker), findsOneWidget);
    expect(find.byType(DestinationMarker), findsNothing);

    await _drain(tester);
  });

  testWidgets('pilihan manual tidak ditimpa lokasi perangkat yang datang belakangan', (
    tester,
  ) async {
    // GPS sengaja lambat: pengguna sempat memilih titik jemput sendiri dulu.
    final location = _FakeLocationService(delay: const Duration(seconds: 2));
    final container = await _pumpBooking(tester, location: location);

    expect(location.calls, 1);
    expect(container.read(bookingProvider).pickup, isNull);

    // Pengguna membuka pemilih lokasi, mencari, lalu memilih hasilnya.
    await tester.tap(find.text('JEMPUT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.enterText(find.byType(TextField), 'braga');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    await tester.tap(find.text('Jl. Braga No. 5'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final chosen = container.read(bookingProvider).pickup;
    expect(chosen?.address, 'Jl. Braga No. 5');

    // Lokasi perangkat baru tiba setelahnya — tidak boleh menimpa pilihan itu.
    await tester.pump(const Duration(seconds: 2));
    expect(container.read(bookingProvider).pickup?.address, 'Jl. Braga No. 5');
    expect(find.text('Jl. Asia Afrika No. 1'), findsNothing);

    await _drain(tester);
  });
}
