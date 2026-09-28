import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as perm;

import '../../core/models/models.dart';

/// Result of a location permission request.
enum LocationPermissionStatus { granted, denied, permanentlyDenied }

class LocationServiceException implements Exception {
  LocationServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Wraps platform location + permission handling.
class LocationService {
  Future<LocationPermissionStatus> requestPermission() async {
    final status = await perm.Permission.location.request();
    return switch (status) {
      perm.PermissionStatus.granted ||
      perm.PermissionStatus.limited => LocationPermissionStatus.granted,
      perm.PermissionStatus.permanentlyDenied =>
        LocationPermissionStatus.permanentlyDenied,
      _ => LocationPermissionStatus.denied,
    };
  }

  Future<LocationPermissionStatus> get permissionStatus async {
    final status = await perm.Permission.location.status;
    return switch (status) {
      perm.PermissionStatus.granted ||
      perm.PermissionStatus.limited => LocationPermissionStatus.granted,
      perm.PermissionStatus.permanentlyDenied =>
        LocationPermissionStatus.permanentlyDenied,
      _ => LocationPermissionStatus.denied,
    };
  }

  Future<LocationPoint> getCurrentLocation() async {
    final granted = await Geolocator.checkPermission();
    if (granted == LocationPermission.denied) {
      final requested = await Geolocator.requestPermission();
      if (requested == LocationPermission.denied) {
        throw LocationServiceException('Izin lokasi diperlukan');
      }
    }
    if (granted == LocationPermission.deniedForever) {
      throw LocationServiceException('Izin lokasi ditolak permanen');
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );

    return LocationPoint(
      latitude: position.latitude,
      longitude: position.longitude,
      address: 'Lokasi saat ini',
    );
  }

  Future<void> openAppSettings() => perm.openAppSettings();
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(),
);
