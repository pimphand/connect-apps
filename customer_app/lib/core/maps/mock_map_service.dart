import 'dart:math' as math;

import 'map_service.dart';
import 'map_types.dart';

/// Development-only mock implementation.
/// Replace with a real provider (e.g. Google Maps) via [mapServiceProvider].
class MockMapService implements MapService {
  static const _searchResults = [
    LocationResult(
      latitude: -6.2088,
      longitude: 106.8456,
      address: 'RS Agung, Jakarta',
      label: 'Menteng, Jakarta Pusat',
    ),
    LocationResult(
      latitude: -6.2146,
      longitude: 106.8110,
      address: 'Kantor, Gedung Prima Lt. 8',
      label: 'Setiabudi, Jakarta Selatan',
    ),
    LocationResult(
      latitude: -6.1754,
      longitude: 106.8272,
      address: 'Rumah, Jl. Melati No. 14',
      label: 'Gambir, Jakarta Pusat',
    ),
  ];

  @override
  Future<List<LocationResult>> search(String query) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (query.trim().length < 3) return const [];
    return _searchResults;
  }

  @override
  Future<LocationResult> searchLocation(String query) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return _searchResults.last;
  }

  @override
  Future<LocationResult> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return LocationResult(
      latitude: latitude,
      longitude: longitude,
      address: 'Lokasi dipilih dari peta',
      label: 'Lokasi saat ini',
    );
  }

  @override
  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));

    double distanceMeters = 0;
    final points = <MapPoint>[origin.toPoint()];
    const steps = 20;
    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      final lat =
          origin.latitude + (destination.latitude - origin.latitude) * t;
      final lon =
          origin.longitude + (destination.longitude - origin.longitude) * t;
      points.add(MapPoint(latitude: lat, longitude: lon));
      if (i == steps) {
        distanceMeters = _haversineMeters(origin, destination);
      }
    }

    final km = distanceMeters / 1000;
    const speedKph = 30.0;
    final durationSeconds = (km / speedKph * 3600).round();

    return RouteResult(
      distanceMeters: distanceMeters.round(),
      durationSeconds: durationSeconds,
      points: points,
    );
  }
}

extension on LocationResult {
  MapPoint toPoint() => MapPoint(latitude: latitude, longitude: longitude);
}

double _haversineMeters(LocationResult a, LocationResult b) {
  const earthRadius = 6371000.0;
  final dLat = _toRad(b.latitude - a.latitude);
  final dLon = _toRad(b.longitude - a.longitude);
  final lat1 = _toRad(a.latitude);
  final lat2 = _toRad(b.latitude);

  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.pow(math.sin(dLon / 2), 2) * math.cos(lat1) * math.cos(lat2);
  return 2 * earthRadius * math.asin(math.sqrt(h));
}

double _toRad(double deg) => deg * math.pi / 180;

