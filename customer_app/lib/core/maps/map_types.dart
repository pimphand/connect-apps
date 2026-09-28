import 'package:freezed_annotation/freezed_annotation.dart';

part 'map_types.freezed.dart';

@freezed
abstract class LocationResult with _$LocationResult {
  const factory LocationResult({
    required double latitude,
    required double longitude,
    required String address,
  }) = _LocationResult;
}

@freezed
abstract class RouteResult with _$RouteResult {
  const factory RouteResult({
    required int distanceMeters,
    required int durationSeconds,
    required List<MapPoint> points,
  }) = _RouteResult;
}

@freezed
abstract class MapPoint with _$MapPoint {
  const factory MapPoint({
    required double latitude,
    required double longitude,
  }) = _MapPoint;
}
