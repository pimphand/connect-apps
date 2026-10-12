// Redesain booking (R3, §6 `docs/customer_app_redesign.md`):
// 1. stepper alamat seragam `place_outlined` — jemput & tujuan satu varian ikon,
// 2. baris alamat aktif & opsi pembayaran terpilih ditandai AnimatedContainer
//    (garis + latar) yang bergerak halus, bukan muncul mendadak,
// 3. harga berubah dengan crossfade angka (CrossfadeText), bukan loncat.
//
// Repository/peta/lokasi di-override supaya test tidak menyentuh jaringan,
// GPS asli, atau plugin platform.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/location/location_service.dart';
import 'package:connect/core/maps/map_service.dart';
import 'package:connect/core/maps/map_types.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/core/theme/app_icons.dart';
import 'package:connect/core/theme/app_theme.dart';
import 'package:connect/core/widgets/crossfade_text.dart';
import 'package:connect/features/booking/presentation/booking_screen.dart';

const _devicePoint = LocationPoint(
  latitude: -6.9175,
  longitude: 107.6191,
  address: 'Lokasi saat ini',
);

class _FixedLocationService extends LocationService {
  @override
  Future<LocationPoint> getCurrentLocation() async => _devicePoint;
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

Future<ProviderContainer> _pumpBooking(
  WidgetTester tester, {
  ApiLocation? destination,
}) async {
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
      mapServiceProvider.overrideWithValue(_FixedMapService()),
      locationServiceProvider.overrideWithValue(_FixedLocationService()),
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

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));

  return container;
}

/// Selesaii timer tiruan yang masih menggantung supaya test bersih.
Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// `AnimatedContainer` pertama yang berada di atas [label] (baris itu sendiri).
AnimatedContainer? _containerAbove(String label) {
  final candidates = find
      .ancestor(of: find.text(label), matching: find.byType(AnimatedContainer))
      .evaluate()
      .map((e) => e.widget)
      .whereType<AnimatedContainer>();
  return candidates.isEmpty ? null : candidates.first;
}

Border? _borderOf(AnimatedContainer? container) {
  final decoration = container?.decoration;
  if (decoration is BoxDecoration && decoration.border is Border) {
    return decoration.border as Border;
  }
  return null;
}

void main() {
  testWidgets('stepper alamat seragam: jemput & tujuan sama-sama place_outlined', (
    tester,
  ) async {
    await _pumpBooking(tester);

    // Dua baris alamat, satu varian ikon — tidak ada `my_location` di stepper.
    expect(find.byIcon(AppIcons.locationLabel), findsNWidgets(2));
    expect(find.byIcon(AppIcons.myLocation), findsNothing);
    expect(find.text('JEMPUT'), findsOneWidget);
    expect(find.text('TUJUAN'), findsOneWidget);

    await _drain(tester);
  });

  testWidgets('baris alamat terpilih ditandai garis + latar yang berpindah', (
    tester,
  ) async {
    await _pumpBooking(tester);
    await _drain(tester);

    // GPS mengisi titik jemput → target pindah ke tujuan: penanda di TUJUAN.
    final pickup = _containerAbove('JEMPUT');
    final drop = _containerAbove('TUJUAN');
    expect(pickup, isNotNull);
    expect(drop, isNotNull);
    expect(_borderOf(drop)?.top.color, AppColors.primary);
    expect(_borderOf(pickup)?.top.color, Colors.transparent);

    // Pindah target ke titik jemput → penanda ikut berpindah (teranimasi:
    // wujudnya AnimatedContainer, bukan muncul mendadak).
    await tester.tap(find.text('JEMPUT'));
    await tester.pumpAndSettle();

    expect(_borderOf(_containerAbove('JEMPUT'))?.top.color, AppColors.primary);
    expect(_borderOf(_containerAbove('TUJUAN'))?.top.color, Colors.transparent);
  });

  testWidgets('opsi pembayaran terpilih ditandai AnimatedContainer garis + latar', (
    tester,
  ) async {
    // Tujuan sudah ada → tarif terhitung → panel opsi pembayaran tampil.
    const destination = ApiLocation(
      address: 'Jl. Merdeka No. 5',
      lat: -6.9271,
      lng: 107.6330,
    );
    await _pumpBooking(tester, destination: destination);
    await _drain(tester);

    // Opsi terpilih awal = Tunai (metode tersedia pertama).
    final cash = _containerAbove('Tunai');
    final pay = _containerAbove('ConnectPay');
    expect(cash, isNotNull);
    expect(pay, isNotNull);
    expect(_borderOf(cash)?.top.color, AppColors.primary);
    expect(_borderOf(pay)?.top.color, Colors.transparent);

    await tester.tap(find.text('ConnectPay'));
    await tester.pumpAndSettle();

    expect(_borderOf(_containerAbove('ConnectPay'))?.top.color, AppColors.primary);
    expect(_borderOf(_containerAbove('Tunai'))?.top.color, Colors.transparent);
  });

  testWidgets('harga tampil lewat CrossfadeText — berubah tanpa loncat', (
    tester,
  ) async {
    const destination = ApiLocation(
      address: 'Jl. Merdeka No. 5',
      lat: -6.9271,
      lng: 107.6330,
    );
    await _pumpBooking(tester, destination: destination);
    await _drain(tester);

    // Tarif terhitung (mock) → harga memakai crossfade, bukan Teks biasa.
    expect(find.byType(CrossfadeText), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(CrossfadeText),
        matching: find.textContaining('Total'),
      ),
      findsOneWidget,
    );

    // Rincian tarif disembunyikan — hanya tampilan total yang tampil
    // (permintaan 9 Okt 2026, cakupan "detail order + booking").
    expect(find.text('Tarif dasar'), findsNothing);
    expect(find.text('Biaya platform'), findsNothing);
    expect(find.text('Diskon'), findsNothing);
    // Tombol utama pesan aktif setelah tarif siap.
    expect(find.text('Pesan sekarang'), findsOneWidget);
  });
}
