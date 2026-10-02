import 'dart:math' as math;

import '../models/api_models.dart';
import 'http_map_service.dart';

/// Ambang dan tempo deteksi "driver keluar jalur".
///
/// Dikumpulkan di satu tempat supaya perilakunya bisa diuji tanpa GPS, peta, atau
/// jaringan: seluruh keputusan di bawah ini murni fungsi dari posisi + garis rute + waktu.
class OffRoutePolicy {
  const OffRoutePolicy({
    this.thresholdMeters = 60,
    this.reAnchorAfter = const Duration(minutes: 1),
    this.regenerateCooldown = const Duration(seconds: 15),
    this.stationaryRadiusMeters = 20,
    this.movedSinceRegenerateMeters = 60,
  });

  /// Jarak maksimum posisi mentah dari garis rute sebelum dianggap keluar jalur.
  ///
  /// 60 m memberi ruang untuk akurasi GPS di jalan lebar/persimpangan; garis rute
  /// leg `pickup` dibekukan di server, jadi toleransi ini juga menutup selisih kecil
  /// antara posisi driver nyata dan garis yang tersimpan.
  final double thresholdMeters;

  /// Lama keluar jalur berturut-turut sebelum titik asal pengganti diambil dari
  /// **titik diam terakhir** (mis. driver berhenti di lampu merah di luar jalur),
  /// bukan dari posisi saat ini yang masih bisa bergeser.
  final Duration reAnchorAfter;

  /// Jeda minimum antar permintaan generate ulang: penyedia rute publik tidak perlu
  /// dipanggil setiap kali GPS melapor.
  final Duration regenerateCooldown;

  /// Perpindahan antar dua pembacaan GPS yang masih dihitung "diam".
  final double stationaryRadiusMeters;

  /// Perpindahan minimum dari titik generate ulang terakhir sebelum garis layak dihitung
  /// ulang — mencegah permintaan berulang saat driver berhenti.
  final double movedSinceRegenerateMeters;
}

/// Keputusan satu pembaruan posisi terhadap jalur tetap.
enum OffRouteDecision {
  /// Di jalur (atau belum ada jalur untuk dibandingkan).
  onRoute,

  /// Keluar jalur, tetapi belum saatnya generate ulang (cooldown / belum berpindah).
  waiting,

  /// Keluar jalur: generate ulang dari posisi saat ini.
  regenerateFromPosition,

  /// Keluar jalur cukup lama sambil diam: generate ulang dari titik diam terakhir.
  regenerateFromAnchor,
}

/// Hasil satu pembaruan posisi mentah: apakah keluar jalur, dan apa yang perlu dilakukan.
class OffRouteResult {
  const OffRouteResult({
    required this.offRoute,
    required this.distanceMeters,
    required this.decision,
    this.anchor,
  });

  final bool offRoute;

  /// Jarak posisi mentah ke garis rute (meter); `double.infinity` bila garis belum ada.
  final double distanceMeters;
  final OffRouteDecision decision;

  /// Titik asal yang dipakai saat [decision] meminta generate ulang.
  final ApiRoutePoint? anchor;
}

/// Mesin keputusan keluar-jalur untuk satu perjalanan.
///
/// State-nya hanya bergantung pada urutan posisi yang diterima (`update`), sehingga
/// pemanggil (controller order aktif) cukup menyalurkan pembacaan GPS mentah dan
/// mengeksekusi [OffRouteResult.decision]-nya.
class OffRouteTracker {
  OffRouteTracker({this.policy = const OffRoutePolicy()});

  final OffRoutePolicy policy;

  DateTime? _offRouteSince;
  DateTime? _lastRegenerateAt;
  ApiRoutePoint? _lastRegenerateFrom;
  ApiRoutePoint? _lastFix;
  ApiRoutePoint? _lastStationary;
  bool _stationary = true;
  bool _anchored = false;

  /// Memperbarui deteksi dengan satu posisi mentah.
  ///
  /// [route] adalah **jalur tetap** yang dibandingkan (garis yang sudah ditetapkan),
  /// bukan hasil generate ulang — supaya lama keluar jalur tidak ter-reset setiap kali
  /// garis pengganti digambar.
  OffRouteResult update({
    required ApiRoutePoint position,
    required List<ApiRoutePoint> route,
    required DateTime at,
  }) {
    _trackStationary(position);

    if (route.length < 2) {
      return const OffRouteResult(
        offRoute: false,
        distanceMeters: 0,
        decision: OffRouteDecision.onRoute,
      );
    }

    final distance = distanceToPolylineMeters(position, route);

    if (distance <= policy.thresholdMeters) {
      _offRouteSince = null;
      _anchored = false;
      _lastRegenerateAt = null;
      _lastRegenerateFrom = null;

      return OffRouteResult(
        offRoute: false,
        distanceMeters: distance,
        decision: OffRouteDecision.onRoute,
      );
    }

    final since = _offRouteSince ??= at;
    final offFor = at.difference(since);

    // Setelah keluar jalur cukup lama sambil diam, rute digambar ulang dari titik diam
    // terakhir. Sekali per periode keluar-jalur (`_anchored`) supaya tidak berulang
    // selama driver masih berhenti di titik yang sama.
    if (offFor >= policy.reAnchorAfter && _stationary && !_anchored) {
      final anchor = _lastStationary ?? position;
      _anchored = true;
      _lastRegenerateAt = at;
      _lastRegenerateFrom = anchor;

      return OffRouteResult(
        offRoute: true,
        distanceMeters: distance,
        decision: OffRouteDecision.regenerateFromAnchor,
        anchor: anchor,
      );
    }

    if (_shouldRegenerate(at, position)) {
      _lastRegenerateAt = at;
      _lastRegenerateFrom = position;

      return OffRouteResult(
        offRoute: true,
        distanceMeters: distance,
        decision: OffRouteDecision.regenerateFromPosition,
        anchor: position,
      );
    }

    return OffRouteResult(
      offRoute: true,
      distanceMeters: distance,
      decision: OffRouteDecision.waiting,
      anchor: position,
    );
  }

  bool _shouldRegenerate(DateTime at, ApiRoutePoint position) {
    final lastAt = _lastRegenerateAt;
    final lastFrom = _lastRegenerateFrom;

    // Belum pernah generate ulang untuk periode ini: lakukan sekarang.
    if (lastAt == null || lastFrom == null) return true;
    if (at.difference(lastAt) < policy.regenerateCooldown) return false;

    return haversineMeters(
          lastFrom.lat,
          lastFrom.lng,
          position.lat,
          position.lng,
        ) >=
        policy.movedSinceRegenerateMeters;
  }

  void _trackStationary(ApiRoutePoint position) {
    final previous = _lastFix;
    _lastFix = position;

    if (previous == null) {
      _lastStationary = position;
      _stationary = true;
      return;
    }

    final moved = haversineMeters(
      previous.lat,
      previous.lng,
      position.lat,
      position.lng,
    );
    _stationary = moved <= policy.stationaryRadiusMeters;
    if (_stationary) _lastStationary = position;
  }

  /// Memulai periode keluar-jalur baru — dipakai saat geometri jalur tetap berganti
  /// (mis. leg penjemputan → pengantaran). Titik diam terakhir dipertahankan karena
  /// ia masih menjelaskan di mana driver benar-benar berada.
  void resetStint() {
    _offRouteSince = null;
    _anchored = false;
    _lastRegenerateAt = null;
    _lastRegenerateFrom = null;
  }
}

/// Jarak terdekat (meter) dari [point] ke garis [route].
///
/// Diukur ke **setiap segmen**, bukan hanya verteks, supaya ruas lurus panjang tetap
/// terdeteksi benar. `double.infinity` bila garis belum punya cukup titik.
double distanceToPolylineMeters(ApiRoutePoint point, List<ApiRoutePoint> route) {
  if (route.isEmpty) return double.infinity;
  if (route.length == 1) {
    return haversineMeters(point.lat, point.lng, route.first.lat, route.first.lng);
  }

  var nearest = double.infinity;
  for (var i = 0; i < route.length - 1; i++) {
    final distance = _distanceToSegmentMeters(point, route[i], route[i + 1]);
    if (distance < nearest) nearest = distance;
  }

  return nearest;
}

/// Jarak titik ke satu segmen, dihitung pada bidang datar lokal (meter). Cukup akurat
/// untuk puluhan meter di sekitar titik, tanpa proyeksi geodesik yang mahal.
double _distanceToSegmentMeters(
  ApiRoutePoint point,
  ApiRoutePoint from,
  ApiRoutePoint to,
) {
  const metersPerDegreeLat = 111320.0;
  final metersPerDegreeLng =
      metersPerDegreeLat * math.cos(point.lat * math.pi / 180);

  // Titik acuan (0,0) adalah [point] sendiri.
  final ax = (from.lng - point.lng) * metersPerDegreeLng;
  final ay = (from.lat - point.lat) * metersPerDegreeLat;
  final bx = (to.lng - point.lng) * metersPerDegreeLng;
  final by = (to.lat - point.lat) * metersPerDegreeLat;

  final dx = bx - ax;
  final dy = by - ay;
  final lengthSquared = dx * dx + dy * dy;

  var t = lengthSquared == 0 ? 0.0 : -(ax * dx + ay * dy) / lengthSquared;
  t = t.clamp(0.0, 1.0);

  final closestX = ax + dx * t;
  final closestY = ay + dy * t;
  return math.sqrt(closestX * closestX + closestY * closestY);
}

/// Arah hadap (derajat, 0 = utara) dari [from] ke [to].
///
/// Dipakai menggambar ikon motor saat posisinya di luar jalur: `bearing_degrees` dari
/// server mengikuti garis rute, jadi ia tidak lagi mewakili arah gerak sebenarnya.
double bearingBetween(ApiRoutePoint from, ApiRoutePoint to) {
  final fromLat = from.lat * math.pi / 180;
  final toLat = to.lat * math.pi / 180;
  final dLng = (to.lng - from.lng) * math.pi / 180;

  final y = math.sin(dLng) * math.cos(toLat);
  final x =
      math.cos(fromLat) * math.sin(toLat) -
      math.sin(fromLat) * math.cos(toLat) * math.cos(dLng);

  final degrees = math.atan2(y, x) * 180 / math.pi;
  return (degrees + 360) % 360;
}
