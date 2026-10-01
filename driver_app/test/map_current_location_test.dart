// Peta driver harus berpusat di **lokasi saat ini**, bukan tertahan di tampilan netral.
//
// Regresi yang dijaga: posisi GPS selalu tiba *setelah* peta dibangun (pembacaan lokasi
// async). Sebelumnya kedatangan itu tidak pernah menggerakkan kamera — tanda tangan konten
// peta mengabaikan `currentLocation` — sehingga driver melihat peta Indonesia pada zoom
// negara dan merasa "peta tidak sesuai lokasi saya". Sekarang, selama belum ada konten
// (rute/titik), kedatangan posisi memindahkan kamera ke sana; kalau sudah ada konten,
// kamera tetap membingkai rute supaya tidak melawan driver yang sedang membacanya.

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:connect_driver/core/maps/ride_map.dart';
import 'package:connect_driver/core/models/api_models.dart';

/// Titik perangkat (sekitar Malioboro, Yogyakarta).
const _deviceLocation = LatLng(-7.7956, 110.3695);

const _pickup = ApiLocation(address: 'Jemput', lat: -7.7956, lng: 110.3695);
const _destination = ApiLocation(address: 'Tujuan', lat: -7.8500, lng: 110.4000);

final _route = <ApiRoutePoint>[
  const ApiRoutePoint(lat: -7.7956, lng: 110.3695),
  const ApiRoutePoint(lat: -7.8500, lng: 110.4000),
];

Distance get _distance => const Distance();

Future<void> _pump(
  WidgetTester tester, {
  required MapController controller,
  required LatLng? current,
  List<ApiRoutePoint> route = const [],
  ApiLocation? pickup,
  ApiLocation? destination,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RideMap(
          mapController: controller,
          currentLocation: current,
          route: route,
          pickup: pickup,
          destination: destination,
          // Padding simetris supaya pusat kamera berimpit dengan titik. Padding asimetris
          // (dipakai beranda) memang sengaja menggeser pusat ke area yang tidak tertutup
          // kartu bawah, jadi tidak cocok untuk menguji pemusatan.
          fitPadding: const EdgeInsets.all(48),
        ),
      ),
    ),
  );

  // Satu pump membangun peta, satu untuk `addPostFrameCallback` (kamera awal), dan satu
  // lagi supaya perpindahan kamera dari `didUpdateWidget` ikut tergambar.
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

/// Melepas peta beserta timer pemuatan tile-nya sebelum test berakhir.
Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

double _metersFromCenter(MapController controller, LatLng target) => _distance(
  LatLng(controller.camera.center.latitude, controller.camera.center.longitude),
  target,
);

void main() {
  testWidgets('posisi yang tiba setelah peta dibangun memindahkan kamera', (
    tester,
  ) async {
    final controller = MapController();

    // Awal: belum ada posisi → tampilan netral pada zoom negara, bukan kota yang salah.
    await _pump(tester, controller: controller, current: null);
    expect(controller.camera.zoom, closeTo(kUnknownLocationZoom, 0.01));

    // GPS selesai: posisi masuk tanpa konten apa pun.
    await _pump(tester, controller: controller, current: _deviceLocation);

    expect(_metersFromCenter(controller, _deviceLocation), lessThan(50));
    expect(
      controller.camera.zoom,
      closeTo(const RideMap().initialZoom, 0.01),
    );

    await _dispose(tester);
  });

  testWidgets('posisi yang sudah ada sejak awal langsung jadi pusat', (
    tester,
  ) async {
    final controller = MapController();

    await _pump(tester, controller: controller, current: _deviceLocation);

    expect(_metersFromCenter(controller, _deviceLocation), lessThan(50));
    expect(
      controller.camera.zoom,
      closeTo(const RideMap().initialZoom, 0.01),
    );

    await _dispose(tester);
  });

  testWidgets('saat ada rute, perubahan posisi tidak menggeser kamera dari rute', (
    tester,
  ) async {
    final controller = MapController();

    await _pump(
      tester,
      controller: controller,
      current: _deviceLocation,
      route: _route,
      pickup: _pickup,
      destination: _destination,
    );
    final before = controller.camera.center;

    // Posisi bergeser ±1 km; kamera harus tetap membingkai rute yang sama.
    await _pump(
      tester,
      controller: controller,
      current: const LatLng(-7.8056, 110.3695),
      route: _route,
      pickup: _pickup,
      destination: _destination,
    );

    final after = controller.camera.center;
    expect(after.latitude, closeTo(before.latitude, 1e-9));
    expect(after.longitude, closeTo(before.longitude, 1e-9));

    await _dispose(tester);
  });
}
