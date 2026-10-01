import 'dart:math' as math;

import 'package:dio/dio.dart';

import 'map_service.dart';
import 'map_types.dart';

/// Penyedia peta/navigasi berbasis OpenStreetMap — pasangan Leaflet di sisi data:
///
/// - **Nominatim** untuk cari lokasi & reverse geocode (sama seperti autocomplete
///   alamat di aplikasi ojol).
/// - **OSRM** (`routing.openstreetmap.de`) untuk geometri rute pratinjau di layar
///   booking. Backend memakai profil yang sama (`routed-car`) supaya garis di app
///   dan garis tersimpan di server tidak berbeda jauh.
///
/// Catatan penting dari `admin_api/src/lib/routing.ts`: profil ditentukan **host**,
/// bukan path, dan `overview=full&geometries=geojson` wajib supaya polyline utuh
/// (bukan 2 titik). Karena itu URL di bawah tidak boleh diubah tanpa menguji ulang.
class HttpMapService implements MapService {
  HttpMapService({Dio? dio}) : _dio = dio ?? Dio(_options);

  static final BaseOptions _options = BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 12),
    headers: {
      'Accept': 'application/json',
      // Wajib menurut kebijakan Nominatim; di web header ini diabaikan browser.
      'User-Agent': 'ConnectCustomerApp/1.0 (contact: dev@connect.id)',
    },
  );

  static const _searchEndpoint = 'https://nominatim.openstreetmap.org/search';
  static const _reverseEndpoint = 'https://nominatim.openstreetmap.org/reverse';
  static const _routingEndpoint =
      'https://routing.openstreetmap.de/routed-car/route/v1/driving';

  final Dio _dio;

  @override
  Future<List<LocationResult>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 3) return const [];

    try {
      final response = await _dio.get<List<dynamic>>(
        _searchEndpoint,
        queryParameters: {
          'q': trimmed,
          'format': 'jsonv2',
          'addressdetails': 1,
          'limit': 8,
          'countrycodes': 'id',
          'accept-language': 'id',
        },
      );

      final results = response.data ?? const [];
      return results
          .whereType<Map>()
          .map(_toLocation)
          .whereType<LocationResult>()
          .toList(growable: false);
    } on DioException {
      return const [];
    }
  }

  @override
  Future<LocationResult> searchLocation(String query) async {
    final results = await search(query);
    if (results.isEmpty) {
      throw const MapServiceException('Lokasi tidak ditemukan');
    }
    return results.first;
  }

  @override
  Future<LocationResult> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        _reverseEndpoint,
        queryParameters: {
          'format': 'jsonv2',
          'lat': latitude,
          'lon': longitude,
          'zoom': 18,
          'accept-language': 'id',
        },
      );

      final body = response.data;
      final displayName = body == null ? null : body['display_name'];
      return LocationResult(
        latitude: latitude,
        longitude: longitude,
        address: displayName is String && displayName.trim().isNotEmpty
            ? displayName.trim()
            : 'Lokasi di peta',
        label: _shortLabel(body?['address']),
      );
    } on DioException {
      // Reverse geocode gagal bukan alasan memblokir pemilihan titik di peta.
      return LocationResult(
        latitude: latitude,
        longitude: longitude,
        address: _coordinateLabel(latitude, longitude),
      );
    }
  }

  @override
  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  }) async {
    final url =
        '$_routingEndpoint/'
        '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}';

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        url,
        queryParameters: const {
          'overview': 'full',
          'geometries': 'geojson',
          'alternatives': 'false',
          'steps': 'false',
        },
      );

      final routes = response.data?['routes'];
      final first = routes is List && routes.isNotEmpty ? routes.first : null;
      if (first is! Map) return fallbackLine(origin, destination);

      final parsed = _parseGeometry(first['geometry']);
      if (parsed.isEmpty) return fallbackLine(origin, destination);

      return RouteResult(
        distanceMeters: (first['distance'] as num?)?.round() ?? 0,
        durationSeconds: (first['duration'] as num?)?.round() ?? 0,
        points: parsed,
      );
    } on DioException {
      // Kontrak sama dengan backend: penyedia rute yang gagal tidak boleh membuat
      // peta kosong — pakai garis lurus dan biarkan layar tetap bisa dipakai.
      return fallbackLine(origin, destination);
    }
  }

  List<MapPoint> _parseGeometry(dynamic geometry) {
    final coordinates = geometry is Map ? geometry['coordinates'] : null;
    if (coordinates is! List) return const [];

    return coordinates
        .whereType<List>()
        .map(
          (pair) => pair.length >= 2
              ? MapPoint(
                  latitude: (pair[1] as num).toDouble(),
                  longitude: (pair[0] as num).toDouble(),
                )
              : null,
        )
        .whereType<MapPoint>()
        .toList(growable: false);
  }

  LocationResult? _toLocation(Map item) {
    final lat = double.tryParse('${item['lat']}');
    final lon = double.tryParse('${item['lon']}');
    final label = item['display_name'];
    if (lat == null || lon == null) return null;

    return LocationResult(
      latitude: lat,
      longitude: lon,
      address: label is String && label.trim().isNotEmpty
          ? label.trim()
          : _coordinateLabel(lat, lon),
      label: _shortLabel(item['address']),
    );
  }

  /// Nama tempat singkat dari blok `address` Nominatim, mis.
  /// "Cikawao, Bandung" — dipakai header beranda supaya tidak menampilkan
  /// alamat lengkap ("Jl. Asia Afrika No. 1, Cikawao, …, Indonesia").
  static String? _shortLabel(dynamic address) {
    if (address is! Map) return null;

    String? pick(List<String> keys) {
      for (final key in keys) {
        final value = address[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      return null;
    }

    // Wilayah setingkat kelurahan/kecamatan di Indonesia, lalu kotanya.
    final area = pick([
      'suburb',
      'village',
      'neighbourhood',
      'quarter',
      'city_district',
    ]);
    final city = pick([
      'city',
      'town',
      'municipality',
      'county',
      'state_district',
      'state',
    ]);

    if (area != null && city != null && area != city) return '$area, $city';
    return area ?? city;
  }
}

/// Garis lurus + asumsi 25 km/jam, sama dengan `fallbackRoute()` di backend.
RouteResult fallbackLine(LocationResult origin, LocationResult destination) {
  final distance = haversineMeters(
    origin.latitude,
    origin.longitude,
    destination.latitude,
    destination.longitude,
  );

  return RouteResult(
    distanceMeters: distance.round(),
    durationSeconds: (distance / 1000 / 25 * 3600).round(),
    points: [
      MapPoint(latitude: origin.latitude, longitude: origin.longitude),
      MapPoint(
        latitude: destination.latitude,
        longitude: destination.longitude,
      ),
    ],
  );
}

double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const earthRadius = 6371000.0;
  final dLat = _toRadians(lat2 - lat1);
  final dLon = _toRadians(lon2 - lon1);

  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.pow(math.sin(dLon / 2), 2) *
          math.cos(_toRadians(lat1)) *
          math.cos(_toRadians(lat2));

  return 2 * earthRadius * math.asin(math.sqrt(h));
}

double _toRadians(double degrees) => degrees * math.pi / 180;

String _coordinateLabel(double lat, double lng) =>
    '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
