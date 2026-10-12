// Kamera peta saat **pengantaran**: harus ikut ke posisi motor, bukan diam di rute.
//
// Regresi yang dijaga: geometri leg `trip` dibekukan server dari titik jemput
// (`warmOrderRoute`), jadi tanda tangan konten peta tidak pernah berubah lagi setelah
// pengantaran dimulai. `autoFit` karena itu berhenti menyentuh kamera, dan ikon motor
// pelan-pelan berjalan keluar layar — persis keluhan "ikon motor tidak center saat
// pengantaran". Yang dikunci di sini:
//
// 1. `followVehicle: true` memusatkan pandangan ke motor (bukan ke tengah rute);
// 2. zoom ditahan `followZoom` meski titiknya cuma satu (tanpa batas itu, fit satu titik
//    berakhir di zoom maksimum peta dan yang terlihat cuma beberapa genteng);
// 3. posisi motor berikutnya tetap diikuti, sampai leg pengantaran selesai;
// 4. tanpa `followVehicle` perilaku lamanya tetap: kamera memasang seluruh rute.

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:connect/core/maps/ride_map.dart';
import 'package:connect/core/models/api_models.dart';

/// Titik jemput dan tujuan sekitar 5 km terpisah — cukup jauh sehingga "memasang seluruh
/// rute" dan "memusatkan ke motor" menghasilkan pandangan yang jelas berbeda.
const _pickup = ApiRoutePoint(lat: -6.9147, lng: 107.6098);
const _destination = ApiRoutePoint(lat: -6.9600, lng: 107.6200);

const _pickupLocation = ApiLocation(
  address: 'Titik jemput',
  lat: -6.9147,
  lng: 107.6098,
);
const _destinationLocation = ApiLocation(
  address: 'Tujuan',
  lat: -6.9600,
  lng: 107.6200,
);

final _route = <ApiRoutePoint>[
  _pickup,
  const ApiRoutePoint(lat: -6.9300, lng: 107.6120),
  _destination,
];

/// Pengantaran berjalan: motor sudah bergerak menjauh dari titik jemput.
const _vehicleOnTrip = ApiRoutePoint(lat: -6.9400, lng: 107.6150);

/// Jarak pandangan ke motor yang masih dianggap "memusatkan" (meter).
///
/// Bukan nol karena `fitPadding` memang menyengaja menggeser pusat kamera ke utara: motor
/// harus jatuh di tengah area peta yang **tidak** tertutup kartu bawah, bukan di tengah
/// layar. Selisihnya ± separuh padding bawah pada zoom ikuti (± 225 m), jadi ambang 600 m
/// tetap membedakan "memusatkan ke motor" dari "memasang rute 5 km" (yang berjarak
/// kilometer dari motor).
const _centeredToleranceMeters = 600.0;

Distance get _distance => const Distance();

Future<void> _pumpMap(
  WidgetTester tester, {
  required MapController controller,
  required ApiRoutePoint vehicle,
  required bool followVehicle,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RideMap(
          route: _route,
          pickup: _pickupLocation,
          destination: _destinationLocation,
          vehicle: vehicle,
          followVehicle: followVehicle,
          mapController: controller,
        ),
      ),
    ),
  );

  // Satu pump membangun peta, satu lagi untuk `addPostFrameCallback` (kamera awal), dan
  // satu lagi supaya perpindahan kamera dari `didUpdateWidget` ikut tergambar.
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

/// Melepas peta beserta timer pemuatan tile-nya sebelum test berakhir.
Future<void> _disposeMap(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('followVehicle: pandangan dipusatkan ke motor, bukan ke tengah rute', (
    tester,
  ) async {
    final controller = MapController();

    await _pumpMap(
      tester,
      controller: controller,
      vehicle: _vehicleOnTrip,
      followVehicle: true,
    );

    final camera = controller.camera;
    final toVehicle = _distance(
      LatLng(camera.center.latitude, camera.center.longitude),
      LatLng(_vehicleOnTrip.lat, _vehicleOnTrip.lng),
    );

    expect(
      toVehicle,
      lessThan(_centeredToleranceMeters),
      reason: 'motor harus jadi pusat pandangan, bukan tergantung di pinggir layar',
    );

    // Rute penuh membentang beberapa kilometer, jadi zoom skala jalan hanya mungkin kalau
    // kamera memang tidak memasang seluruh rute (lihat juga test tanpa followVehicle).
    expect(camera.zoom, closeTo(const RideMap().followZoom, 0.01));

    await _disposeMap(tester);
  });

  testWidgets('followVehicle: posisi motor berikutnya tetap diikuti', (tester) async {
    final controller = MapController();
    const next = ApiRoutePoint(lat: -6.9510, lng: 107.6170);

    await _pumpMap(
      tester,
      controller: controller,
      vehicle: _vehicleOnTrip,
      followVehicle: true,
    );
    await _pumpMap(
      tester,
      controller: controller,
      vehicle: next,
      followVehicle: true,
    );

    // Kamera tidak lagi melompat begitu laporan tiba — ia mengikuti ikon **bertahap**
    // mengikuti animasi (docs/customer_app_redesign.md §5.3). Biarkan animasinya selesai
    // dulu, baru nilai akhirnya diperiksa: kamera harus benar-benar tiba di posisi baru.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    final camera = controller.camera;
    final toVehicle = _distance(
      LatLng(camera.center.latitude, camera.center.longitude),
      LatLng(next.lat, next.lng),
    );

    expect(toVehicle, lessThan(_centeredToleranceMeters));

    await _disposeMap(tester);
  });

  testWidgets('tanpa followVehicle kamera tetap memasang seluruh rute', (tester) async {
    final controller = MapController();

    await _pumpMap(
      tester,
      controller: controller,
      vehicle: _vehicleOnTrip,
      followVehicle: false,
    );

    final camera = controller.camera;
    final toVehicle = _distance(
      LatLng(camera.center.latitude, camera.center.longitude),
      LatLng(_vehicleOnTrip.lat, _vehicleOnTrip.lng),
    );

    // Seluruh rute (5 km) masuk layar, jadi motornya justru jauh dari pusat pandangan.
    expect(camera.zoom, lessThan(const RideMap().followZoom - 1));
    expect(toVehicle, greaterThan(_centeredToleranceMeters));

    await _disposeMap(tester);
  });
}
