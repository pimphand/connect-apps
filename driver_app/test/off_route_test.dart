// Deteksi "driver keluar jalur" dan keputusan generate ulang rute.
//
// Dilepas dari widget supaya seluruh perilakunya diuji tanpa GPS, peta, atau jaringan:
// kapan ikon harus lepas dari `progress.snapped`, kapan garis digambar ulang, dan kapan
// titik asal diambil dari titik diam terakhir (mis. berhenti di lampu merah di luar jalur).

import 'package:flutter_test/flutter_test.dart';

import 'package:connect_driver/core/maps/off_route.dart';
import 'package:connect_driver/core/models/api_models.dart';
import 'package:connect_driver/features/active_order/data/active_order_data.dart';

/// Jalur tetap untuk pengujian: garis lurus sepanjang 0,010° bujur di ekuator (~1.113 m).
/// Di ekuator, 0,001° lintang ≈ 111 m ke utara, sehingga jarak bisa diperiksa manual.
const _route = <ApiRoutePoint>[
  ApiRoutePoint(lat: 0, lng: 0),
  ApiRoutePoint(lat: 0, lng: 0.010),
];

/// Policy kecil agar ambangnya jelas di tiap harapan.
const _policy = OffRoutePolicy(
  thresholdMeters: 50,
  reAnchorAfter: Duration(minutes: 1),
  regenerateCooldown: Duration(seconds: 15),
  stationaryRadiusMeters: 20,
  movedSinceRegenerateMeters: 60,
);

final _t0 = DateTime.utc(2026, 10, 2, 8);

ApiRoutePoint _point(double lat, double lng) => ApiRoutePoint(lat: lat, lng: lng);

void main() {
  group('distanceToPolylineMeters', () {
    test('jarak ke segmen, bukan hanya ke verteks', () {
      // Titik 0,001° di utara tengah-tengah ruas.
      final distance = distanceToPolylineMeters(_point(0.001, 0.005), _route);

      expect(distance, closeTo(111.3, 1.0));
    });

    test('titik yang berada tepat di jalur berjarak nol', () {
      expect(distanceToPolylineMeters(_point(0, 0.005), _route), closeTo(0, 0.5));
    });

    test('titik di luar ujung diukur ke verteks terdekat', () {
      // 0,005° di timur verteks terakhir.
      final distance = distanceToPolylineMeters(_point(0, 0.015), _route);

      expect(distance, closeTo(556, 2.0));
    });

    test('garis kosong tidak bisa jadi pembanding', () {
      expect(distanceToPolylineMeters(_point(0, 0), const []), double.infinity);
    });

    test('garis satu titik dipakai sebagai titik', () {
      final distance = distanceToPolylineMeters(
        _point(0.001, 0),
        const [ApiRoutePoint(lat: 0, lng: 0)],
      );

      expect(distance, closeTo(111.2, 1.0));
    });
  });

  group('bearingBetween', () {
    test('arah hadap mata angin utama', () {
      expect(bearingBetween(_point(0, 0), _point(1, 0)), closeTo(0, 0.5));
      expect(bearingBetween(_point(0, 0), _point(0, 1)), closeTo(90, 0.5));
      expect(bearingBetween(_point(1, 0), _point(0, 0)), closeTo(180, 0.5));
      expect(bearingBetween(_point(0, 1), _point(0, 0)), closeTo(270, 0.5));
    });
  });

  group('OffRouteTracker', () {
    test('posisi di jalur tidak memicu apa pun', () {
      final result = OffRouteTracker(policy: _policy).update(
        position: _point(0, 0.005),
        route: _route,
        at: _t0,
      );

      expect(result.offRoute, isFalse);
      expect(result.decision, OffRouteDecision.onRoute);
    });

    test('keluar jalur pertama langsung digambar ulang dari posisi saat ini', () {
      final position = _point(0.01, 0.005); // ~1.113 m di utara jalur

      final result = OffRouteTracker(policy: _policy).update(
        position: position,
        route: _route,
        at: _t0,
      );

      expect(result.offRoute, isTrue);
      expect(result.decision, OffRouteDecision.regenerateFromPosition);
      expect(result.anchor, position);
    });

    test('dalam masa jeda tidak memanggil penyedia rute berkali-kali', () {
      final tracker = OffRouteTracker(policy: _policy);
      tracker.update(position: _point(0.01, 0.005), route: _route, at: _t0);

      // 5 detik kemudian, sudah berpindah jauh, tetapi jeda 15 detik belum lewat.
      final result = tracker.update(
        position: _point(0.02, 0.005),
        route: _route,
        at: _t0.add(const Duration(seconds: 5)),
      );

      expect(result.offRoute, isTrue);
      expect(result.decision, OffRouteDecision.waiting);
    });

    test('setelah jeda dan berpindah, rute digambar ulang lagi', () {
      final tracker = OffRouteTracker(policy: _policy);
      tracker.update(position: _point(0.01, 0.005), route: _route, at: _t0);

      final result = tracker.update(
        position: _point(0.02, 0.005),
        route: _route,
        at: _t0.add(const Duration(seconds: 20)),
      );

      expect(result.decision, OffRouteDecision.regenerateFromPosition);
    });

    test('satu menit keluar jalur sambil diam: titik asal dari titik diam terakhir', () {
      final tracker = OffRouteTracker(policy: _policy);

      // Mulai keluar jalur dan berjalan.
      tracker.update(position: _point(0.01, 0.005), route: _route, at: _t0);
      tracker.update(
        position: _point(0.02, 0.005),
        route: _route,
        at: _t0.add(const Duration(seconds: 30)),
      );

      // Berhenti di titik itu (mis. lampu merah di luar jalur).
      final stopped = _point(0.02008, 0.005);
      tracker.update(
        position: _point(0.02005, 0.005),
        route: _route,
        at: _t0.add(const Duration(seconds: 45)),
      );

      final result = tracker.update(
        position: stopped,
        route: _route,
        at: _t0.add(const Duration(seconds: 61)),
      );

      expect(result.offRoute, isTrue);
      expect(result.decision, OffRouteDecision.regenerateFromAnchor);
      expect(result.anchor, stopped);
    });

    test('satu menit keluar jalur tetapi masih berjalan tetap pakai posisi saat ini', () {
      final tracker = OffRouteTracker(policy: _policy);
      tracker.update(position: _point(0.01, 0.005), route: _route, at: _t0);
      tracker.update(
        position: _point(0.02, 0.005),
        route: _route,
        at: _t0.add(const Duration(seconds: 30)),
      );

      // 61 detik: masih bergerak jauh dari pembacaan sebelumnya.
      final moving = _point(0.04, 0.005);
      final result = tracker.update(
        position: moving,
        route: _route,
        at: _t0.add(const Duration(seconds: 61)),
      );

      expect(result.decision, OffRouteDecision.regenerateFromPosition);
      expect(result.anchor, moving);
    });

    test('kembali ke jalur menutup periode keluar-jalur', () {
      final tracker = OffRouteTracker(policy: _policy);
      tracker.update(position: _point(0.01, 0.005), route: _route, at: _t0);

      final back = tracker.update(
        position: _point(0.0002, 0.005), // ~22 m dari jalur — masih dalam toleransi
        route: _route,
        at: _t0.add(const Duration(seconds: 10)),
      );
      expect(back.decision, OffRouteDecision.onRoute);

      // Keluar lagi beberapa detik kemudian: jeda dihitung dari awal lagi, jadi langsung
      // digambar ulang (bukan menunggu jeda periode sebelumnya).
      final again = tracker.update(
        position: _point(0.01, 0.005),
        route: _route,
        at: _t0.add(const Duration(seconds: 12)),
      );
      expect(again.decision, OffRouteDecision.regenerateFromPosition);
    });

    test('resetStint memulai hitungan keluar-jalur dari nol saat leg berganti', () {
      final tracker = OffRouteTracker(policy: _policy);
      tracker.update(position: _point(0.01, 0.005), route: _route, at: _t0);
      tracker.resetStint();

      final result = tracker.update(
        position: _point(0.011, 0.005),
        route: _route,
        at: _t0.add(const Duration(seconds: 2)),
      );

      expect(result.decision, OffRouteDecision.regenerateFromPosition);
    });
  });

  group('ActiveOrderState ikon saat keluar jalur', () {
    const progress = ApiRouteProgress(
      snapped: ApiRoutePoint(lat: 1, lng: 2),
      bearingDegrees: 45,
    );
    const raw = ApiRoutePoint(lat: 9, lng: 9);

    test('di jalur memakai posisi snapped dan bearing server', () {
      const state = ActiveOrderState(
        progress: progress,
        rawVehicle: raw,
        rawBearing: 90,
      );

      expect(state.vehicle, const ApiRoutePoint(lat: 1, lng: 2));
      expect(state.bearing, 45);
    });

    test('keluar jalur memakai posisi mentah supaya ikon tetap bergerak', () {
      const state = ActiveOrderState(
        progress: progress,
        offRoute: true,
        rawVehicle: raw,
        rawBearing: 90,
      );

      expect(state.vehicle, raw);
      expect(state.bearing, 90);
    });

    test('keluar jalur tanpa posisi mentah jatuh kembali ke snapped', () {
      const state = ActiveOrderState(progress: progress, offRoute: true);

      expect(state.vehicle, const ApiRoutePoint(lat: 1, lng: 2));
      expect(state.bearing, 45);
    });
  });
}
