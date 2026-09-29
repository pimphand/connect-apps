import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import 'http_map_service.dart';
import 'map_types.dart';
import 'mock_map_service.dart';

/// Error pencarian lokasi yang siap ditampilkan ke pengguna.
class MapServiceException implements Exception {
  const MapServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Abstraction over any map provider (OpenStreetMap/Nominatim/OSRM, Google Maps, …).
/// Swap the concrete implementation without touching feature code.
abstract class MapService {
  /// Beberapa kandidat lokasi untuk autocomplete alamat.
  Future<List<LocationResult>> search(String query);

  /// Hasil tunggal (kandidat pertama) — untuk alur yang tidak butuh daftar.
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

/// Peta & geocoding memakai stack OpenStreetMap (Leaflet di UI, Nominatim + OSRM di data).
final mapServiceProvider = Provider<MapService>((ref) {
  if (AppConfig.useMockRepository) return MockMapService();
  return HttpMapService();
});
