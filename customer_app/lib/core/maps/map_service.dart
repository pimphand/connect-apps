import 'map_types.dart';

/// Abstraction over any map provider (Google Maps, OSRM, etc.).
/// Swap the concrete implementation without touching feature code.
abstract class MapService {
  Future<LocationResult> searchLocation(String query);

  Future<LocationResult> reverseGeocode({
    required double latitude,
    required double longitude,
  });

  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  });
}
