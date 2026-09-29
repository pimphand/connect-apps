// Peta harus memakai **posisi perangkat**, bukan kota yang dipatok di kode.
//
// Regresi yang dijaga: peta dulu default ke koordinat Bandung
// (`RideMap.fallbackCenter`), sehingga pengguna di Yogyakarta melihat peta Kota
// Bandung — seolah aplikasi tahu posisi padahal GPS-nya tidak pernah terbaca.
//
// Dua kondisi yang dikunci:
// 1. koordinat perangkat terbaca (walau alamat gagal diterjemahkan) → peta
//    berpusat di sana dan menampilkan penanda "Anda di sini";
// 2. posisi tidak diketahui (izin ditolak/GPS mati) → peta **tidak** dipaku ke
//    kota mana pun, dan aplikasi tetap bisa dipakai.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/location/location_service.dart';
import 'package:connect/core/maps/map_markers.dart';
import 'package:connect/core/maps/map_service.dart';
import 'package:connect/core/maps/map_types.dart';
import 'package:connect/core/maps/ride_map.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/booking/presentation/booking_screen.dart';

/// Titik tengah Yogyakarta (Malioboro) — posisi pengguna di skenario nyata.
const _jogja = LatLng(-7.7956, 110.3695);

/// Titik bawaan lama yang **tidak boleh** muncul lagi di peta.
const _oldBandungDefault = LatLng(-6.9175, 107.6191);

/// Perangkat berada di Yogyakarta.
class _JogjaLocationService extends LocationService {
  int calls = 0;

  @override
  Future<LocationPoint> getCurrentLocation() async {
    calls++;
    return const LocationPoint(
      latitude: -7.7956,
      longitude: 110.3695,
      address: 'Lokasi saat ini',
    );
  }
}

class _DeniedLocationService extends LocationService {
  @override
  Future<LocationPoint> getCurrentLocation() async =>
      throw LocationServiceException('Izin lokasi ditolak permanen');
}

/// Reverse geocode selalu gagal — mewakili Nominatim yang tidak bisa dihubungi.
/// Koordinat dari GPS tetap harus dipakai.
class _GeocodeFailingMapService implements MapService {
  @override
  Future<LocationResult> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async => throw const MapServiceException('Nominatim tidak bisa dihubungi');

  @override
  Future<List<LocationResult>> search(String query) async => const [];

  @override
  Future<LocationResult> searchLocation(String query) async =>
      throw const MapServiceException('tidak dipakai');

  @override
  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  }) async => throw const MapServiceException('tidak dipakai');
}

/// Hasil pengamatan layar booking. Diambil sebelum peta dilepas karena
/// `flutter_map` menyisakan timer pemuatan tile yang membuat test gagal kalau
/// widget tree masih hidup saat test berakhir.
typedef _Probe = ({
  RideMap map,
  int currentLocationMarkers,
  bool showsPickupHint,
});

Future<_Probe> _pumpBooking(
  WidgetTester tester, {
  required LocationService location,
}) async {
  final container = ProviderContainer(
    overrides: [
      locationServiceProvider.overrideWithValue(location),
      mapServiceProvider.overrideWithValue(_GeocodeFailingMapService()),
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: BookingScreen(serviceType: 'ojek')),
    ),
  );
  // Dua pump: satu membangun peta, satu lagi setelah provider lokasi selesai.
  await tester.pump();
  await tester.pump();

  final probe = (
    map: tester.widget<RideMap>(find.byType(RideMap)),
    currentLocationMarkers: find
        .byType(CurrentLocationMarker)
        .evaluate()
        .length,
    showsPickupHint: find.text('Tentukan titik jemput').evaluate().isNotEmpty,
  );

  // Lepas peta (beserta timer tile-nya) sebelum test berakhir.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));

  return probe;
}

void main() {
  test('peta tidak lagi dipaku ke kota tertentu di kode', () {
    const rideMap = RideMap();

    expect(rideMap.fallbackCenter, isNull);
    expect(rideMap.currentLocation, isNull);
    expect(kUnknownLocationCenter, isNot(_oldBandungDefault));
  });

  testWidgets('peta berpusat di posisi perangkat, bukan kota bawaan', (
    tester,
  ) async {
    final location = _JogjaLocationService();
    final probe = await _pumpBooking(tester, location: location);

    expect(location.calls, 1);
    expect(probe.map.currentLocation, _jogja);
    expect(probe.map.currentLocation, isNot(_oldBandungDefault));

    // Alamat gagal diterjemahkan → titik jemput belum terisi, jadi penanda
    // "Anda di sini" yang menandai posisi pengguna di peta.
    expect(probe.currentLocationMarkers, 1);
    expect(probe.showsPickupHint, isTrue);
  });

  testWidgets('posisi tidak diketahui → peta tidak dipaku ke Bandung', (
    tester,
  ) async {
    final probe = await _pumpBooking(
      tester,
      location: _DeniedLocationService(),
    );

    expect(probe.map.currentLocation, isNull);
    expect(probe.map.fallbackCenter, isNull);
    expect(probe.currentLocationMarkers, 0);

    // Layar tetap bisa dipakai: pengguna menentukan titik jemput sendiri.
    expect(probe.showsPickupHint, isTrue);
  });
}
