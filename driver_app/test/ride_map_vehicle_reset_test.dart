// Titik di peta harus **kembali ke posisi asli perangkat** begitu perjalanan selesai.
//
// Regresi yang dijaga: `RideMap` menyimpan posisi ikon motor di `_to`, dan perubahannya
// hanya dijalankan kalau widget baru masih membawa `vehicle`. Saat order diselesaikan,
// `routeMapContent` sengaja mengosongkan isi peta (lihat `route_map_content.dart`) — tapi
// `_to` tidak ikut dikosongkan, sehingga ikon motor tertinggal di titik terakhir order
// lama dan posisi driver tampak "nyangkut" di order yang sudah selesai. Sesudah perbaikan,
// ikonnya hilang dan penanda posisi berpindah ke `currentLocation` (GPS perangkat).

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:connect_driver/core/maps/map_markers.dart';
import 'package:connect_driver/core/maps/ride_map.dart';
import 'package:connect_driver/core/models/api_models.dart';

/// Titik terakhir order lama (sekitar Malioboro, Yogyakarta).
const _tripEnd = LatLng(-7.8500, 110.4000);

/// Posisi asli perangkat sesudah perjalanan selesai — jauh dari titik akhir order.
const _deviceNow = LatLng(-7.7956, 110.3695);

/// Titik yang sama dalam bentuk geometri rute (posisi ikon motor).
const _tripEndPoint = ApiRoutePoint(lat: -7.8500, lng: 110.4000);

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
  ApiRoutePoint? vehicle,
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
          vehicle: vehicle,
          // Padding simetris supaya pusat kamera berimpit dengan titik yang diuji.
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
  await tester.pump(const Duration(seconds: 2));
}

double _metersFromCenter(MapController controller, LatLng target) => _distance(
  LatLng(controller.camera.center.latitude, controller.camera.center.longitude),
  target,
);

void main() {
  testWidgets('ikon motor tidak tertinggal di titik order lama saat order selesai', (
    tester,
  ) async {
    final controller = MapController();

    // Perjalanan berjalan: rute tergambar dan ikon motor berhenti di titik terakhir.
    await _pump(
      tester,
      controller: controller,
      current: _tripEnd,
      route: _route,
      pickup: _pickup,
      destination: _destination,
      vehicle: _tripEndPoint,
    );
    expect(find.byType(MotorcycleMarker), findsOneWidget);

    // Selesai: seluruh isi peta dikosongkan. Kamera mengikuti posisi perangkat yang
    // masih berada di titik akhir order, jadi ikon motor lama akan berada tepat di
    // tengah layar kalau ia tidak ikut dibersihkan.
    await _pump(tester, controller: controller, current: _tripEnd);

    expect(find.byType(MotorcycleMarker), findsNothing);
    expect(find.byType(CurrentLocationMarker), findsOneWidget);

    await _dispose(tester);
  });

  testWidgets('setelah selesai kamera berpindah ke posisi perangkat yang asli', (
    tester,
  ) async {
    final controller = MapController();

    await _pump(
      tester,
      controller: controller,
      current: _tripEnd,
      route: _route,
      pickup: _pickup,
      destination: _destination,
      vehicle: _tripEndPoint,
    );

    // Order selesai dan GPS membaca posisi asli perangkat yang baru — jauh dari titik
    // akhir order lama. Peta harus menunjuk ke sana, bukan tertahan di rute lama.
    await _pump(tester, controller: controller, current: _deviceNow);

    expect(_metersFromCenter(controller, _deviceNow), lessThan(50));
    expect(controller.camera.zoom, isNot(closeTo(kUnknownLocationZoom, 0.01)));

    await _dispose(tester);
  });

  testWidgets('posisi perangkat yang hilang tidak mengusir kamera ke tampilan netral', (
    tester,
  ) async {
    final controller = MapController();

    // Order selesai, GPS terbaca → kamera sudah menunjuk posisi asli.
    await _pump(tester, controller: controller, current: _deviceNow);

    // Pembacaan ulang berikutnya gagal (izin dicabut / GPS dimatikan): nilai jadi kosong.
    // Peta harus tetap di tempatnya, bukan melompat ke tampilan netral (zoom negara).
    await _pump(tester, controller: controller, current: null);

    expect(_metersFromCenter(controller, _deviceNow), lessThan(50));
    expect(controller.camera.zoom, isNot(closeTo(kUnknownLocationZoom, 0.01)));

    await _dispose(tester);
  });
}
