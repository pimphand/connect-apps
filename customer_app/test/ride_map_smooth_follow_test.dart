// Gerakan ikon motor yang **halus** selama perjalanan — disamakan dengan `driver_app`
// (docs/customer_app_redesign.md §5.3).
//
// Regresi yang dijaga (asal-usulnya: laporan GPS tiba tiap ±5 detik):
//
// 1. Kamera mode ikuti motor hanya dipindah saat laporan tiba → peta melompat tiap laporan
//    sementara ikon meluncur halus, dan keduanya saling bertabrakan. Kini kamera bergerak
//    **bertahap** mengikuti interpolasi tiap frame, jadi posisi di tengah animasi berada
//    di antara titik lama dan titik baru — bukan 0% lalu 100%.
// 2. Laporan baru datang sebelum animasi lama selesai → kalau interpolasi dihitung ulang
//    dari **tujuan** animasi lama, ikon melompat maju (atau mundur). Kini animasi dimulai
//    dari posisi yang sedang tampil.
// 3. Perubahan arah saja (tanpa pindah titik) tidak boleh menggeser kamera sama sekali.

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:connect/core/maps/map_markers.dart';
import 'package:connect/core/maps/ride_map.dart';
import 'package:connect/core/models/api_models.dart';

const _pointA = ApiRoutePoint(lat: -7.8000, lng: 110.3700);
const _pointB = ApiRoutePoint(lat: -7.8050, lng: 110.3750);
const _pointC = ApiRoutePoint(lat: -7.8100, lng: 110.3800);

Distance get _distance => const Distance();

double _meters(MapController controller, ApiRoutePoint target) => _distance(
  LatLng(controller.camera.center.latitude, controller.camera.center.longitude),
  LatLng(target.lat, target.lng),
);

double _metersBetween(LatLng a, LatLng b) => _distance(a, b);

Future<void> _build(
  WidgetTester tester, {
  required MapController controller,
  ApiRoutePoint? vehicle,
  double bearing = 0,
  bool follow = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RideMap(
          mapController: controller,
          currentLocation: LatLng(_pointA.lat, _pointA.lng),
          vehicle: vehicle,
          vehicleBearing: bearing,
          followVehicle: follow,
          // Padding simetris supaya pusat kamera berimpit dengan titik yang diuji.
          fitPadding: const EdgeInsets.all(48),
        ),
      ),
    ),
  );
}

/// Melepas peta beserta timer pemuatan tile-nya sebelum test berakhir.
Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('kamera mengikuti motor bertahap selama animasi, bukan melompat sekali di akhir', (
    tester,
  ) async {
    final controller = MapController();

    // Laporan pertama: motor di titik A, mode ikuti motor aktif.
    await _build(tester, controller: controller, vehicle: _pointA);
    // Satu pump untuk `addPostFrameCallback` (kamera awal mengarah ke A).
    await tester.pump();
    expect(_meters(controller, _pointA), lessThan(50));

    // Laporan kedua: motor bergerak ke B (±790 m).
    await _build(tester, controller: controller, vehicle: _pointB);
    await tester.pump(); // frame pertama animasi (nilai 0 — kamera masih di A)
    await tester.pump(const Duration(milliseconds: 600)); // setengah durasi (1200 ms)

    // Di tengah animasi kamera harus berada DI ANTARA A dan B — bukan masih di A
    // (kamera tidak ikut) dan bukan sudah di B (kamera melompat sekali di akhir).
    final midway = LatLng(
      (_pointA.lat + _pointB.lat) / 2,
      (_pointA.lng + _pointB.lng) / 2,
    );
    final center = controller.camera.center;
    expect(_metersBetween(center, midway), lessThan(150));
    expect(_meters(controller, _pointA), greaterThan(150));
    expect(_meters(controller, _pointB), greaterThan(150));

    // Animasi selesai → kamera berimpit dengan titik tujuan.
    await tester.pump(const Duration(milliseconds: 600));
    expect(_meters(controller, _pointB), lessThan(50));

    await _dispose(tester);
  });

  testWidgets('laporan baru di tengah animasi dimulai dari posisi tampil, tanpa melompat', (
    tester,
  ) async {
    final controller = MapController();

    await _build(tester, controller: controller, vehicle: _pointA);
    await tester.pump();

    await _build(tester, controller: controller, vehicle: _pointB);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600)); // animasi A→B setengah jalan

    final before = controller.camera.center;

    // Laporan ketiga tiba SEBELUM animasi kedua selesai. Kamera tidak boleh melompat
    // ke tujuan animasi lama (B) apalagi langsung ke C — ia harus lanjut dari posisi
    // yang sedang tampil.
    await _build(tester, controller: controller, vehicle: _pointC);
    await tester.pump();
    expect(_metersBetween(controller.camera.center, before), lessThan(100));
    expect(_meters(controller, _pointB), greaterThan(300));

    // Animasi kedua (durasi mengikuti jarak antar laporan, dijepit maksimum 8 detik)
    // berakhir di titik C.
    await tester.pump(const Duration(seconds: 8));
    expect(_meters(controller, _pointC), lessThan(50));

    await _dispose(tester);
  });

  testWidgets('perubahan arah saja tidak menggeser kamera', (tester) async {
    final controller = MapController();

    await _build(tester, controller: controller, vehicle: _pointA, bearing: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Posisi tetap, hanya arah berubah (motor berputar / jalan berbelok).
    await _build(tester, controller: controller, vehicle: _pointA, bearing: 90);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(MotorcycleMarker), findsOneWidget);
    expect(_meters(controller, _pointA), lessThan(50));

    await _dispose(tester);
  });
}
