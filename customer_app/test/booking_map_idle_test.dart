// Pemilih titik gaya Gojek/Grab: pin diam di tengah layar, peta bergerak di
// bawahnya, dan setelah peta berhenti ±2 detik pusat kameralah yang menjadi
// titik (alamat dibaca sekali di akhir — bukan tiap frame).
//
// Empat hal yang dikunci di sini:
// 1. pin sudah terlihat begitu peta dibuka (bukan menunggu gestur),
// 2. pin tidak ikut bergeser mengikuti peta — hanya layarnya yang tetap,
// 3. titik baru terpasang HANYA setelah peta berhenti 2 detik,
// 4. tanpa geseran pengguna, penyetelan kamera programatik tidak pernah
//    dianggap sebagai pilihan titik.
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
import 'package:connect/core/maps/ride_map.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/core/theme/app_icons.dart';
import 'package:connect/features/booking/data/booking_data.dart';
import 'package:connect/features/booking/presentation/booking_screen.dart';

const _devicePoint = LocationPoint(
  latitude: -6.9175,
  longitude: 107.6191,
  address: 'Lokasi saat ini',
);

class _FakeLocationService extends LocationService {
  @override
  Future<LocationPoint> getCurrentLocation() async => _devicePoint;
}

/// Peta palsu yang mencatat tiap reverse geocode — dipakai untuk memastikan
/// alamat hanya dibaca saat peta berhenti, bukan selama digeser.
class _RecordingMapService implements MapService {
  final List<({double latitude, double longitude})> geocodes = [];

  @override
  Future<LocationResult> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async {
    geocodes.add((latitude: latitude, longitude: longitude));
    return LocationResult(
      latitude: latitude,
      longitude: longitude,
      address: 'Jl. Asia Afrika No. 1',
      label: 'Cikawao, Bandung',
    );
  }

  @override
  Future<List<LocationResult>> search(String query) async => const [];

  @override
  Future<LocationResult> searchLocation(String query) async =>
      throw const MapServiceException('tidak dipakai');

  @override
  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  }) async =>
      throw const MapServiceException('tidak dipakai');
}

Future<(ProviderContainer, _RecordingMapService)> _pumpBooking(
  WidgetTester tester,
) async {
  final mapService = _RecordingMapService();
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
      mapServiceProvider.overrideWithValue(mapService),
      locationServiceProvider.overrideWithValue(_FakeLocationService()),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: BookingScreen(serviceType: 'ojek'),
      ),
    ),
  );

  // `initState` menunggu frame pertama, lalu membaca lokasi perangkat.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));

  return (container, mapService);
}

/// Menuntaskan semua timer yang masih berjalan supaya tidak menggantung
/// saat test berakhir.
Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 3));

void main() {
  testWidgets('pin sudah terlihat saat peta dibuka, ikonnya mengikuti target', (
    tester,
  ) async {
    final (container, _) = await _pumpBooking(tester);

    // GPS mengisi titik jemput → target pindah ke tujuan.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final pin = find.byType(CenterPinMarker);
    expect(pin, findsOneWidget, reason: 'pin wajib ada sejak peta dibuka');
    expect(
      find.descendant(of: pin, matching: find.byIcon(AppIcons.locationPin)),
      findsOneWidget,
      reason: 'target tujuan → pin ber-ikon pin tujuan (merah)',
    );
    expect(container.read(bookingProvider).drop, isNull);

    await _drain(tester);
  });

  testWidgets('geser peta → pin diam di layar, berhenti 2 detik → jadi titik', (
    tester,
  ) async {
    final (container, mapService) = await _pumpBooking(tester);

    // GPS mengisi titik jemput → target pindah ke tujuan.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(container.read(bookingProvider).drop, isNull);

    final pin = find.byType(CenterPinMarker);
    final pinBeforeDrag = tester.getCenter(pin);
    final geocodesBefore = mapService.geocodes.length;

    await tester.timedDrag(
      find.byType(RideMap),
      const Offset(160, 90),
      const Duration(milliseconds: 300),
    );
    await tester.pump();

    // Pin menempel di titik yang sama di layar — peta yang bergerak di
    // bawahnya, bukan pinnya yang ikut mengikuti koordinat.
    expect(
      tester.getCenter(pin),
      pinBeforeDrag,
      reason: 'pin dipaku di tengah layar, tidak ikut menggeser peta',
    );

    // Peta baru berhenti sebentar → titik belum boleh terpasang.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(
      container.read(bookingProvider).drop,
      isNull,
      reason: 'belum 2 detik setelah berhenti, titik belum ditetapkan',
    );
    expect(mapService.geocodes.length, geocodesBefore);

    // Lewat 2 detik tanpa gerakan baru → pusat kamera menjadi tujuan.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    final drop = container.read(bookingProvider).drop;
    expect(
      drop,
      isNotNull,
      reason: 'peta berhenti ±2 detik → pusat kamera jadi titik tujuan',
    );
    expect(drop!.address, 'Jl. Asia Afrika No. 1');
    expect(
      drop.lat,
      isNot(closeTo(_devicePoint.latitude, 1e-6)),
      reason: 'koordinatnya mengikuti pusat kamera hasil geseran',
    );
    // Alamat dibaca sekali di akhir — bukan selama peta digeser.
    expect(mapService.geocodes.length, geocodesBefore + 1);

    await _drain(tester);
  });

  testWidgets('tanpa geseran pengguna, kamera dipusatkan bukan jadi titik', (
    tester,
  ) async {
    final (container, _) = await _pumpBooking(tester);

    // GPS mengisi titik jemput; kamera dipusatkan ke titik beberapa kali
    // lewat gerakan programatik — tidak ada satupun yang boleh jadi tujuan.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(const Duration(seconds: 3));

    expect(container.read(bookingProvider).drop, isNull);
    expect(container.read(bookingProvider).pickup, isNotNull);

    await _drain(tester);
  });
}
