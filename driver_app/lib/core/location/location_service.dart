import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as perm;

import '../../app/config/app_config.dart';
import '../../core/models/models.dart';
import '../maps/map_service.dart';
import '../maps/map_types.dart';

/// Result of a location permission request.
enum LocationPermissionStatus { granted, denied, permanentlyDenied }

class LocationServiceException implements Exception {
  LocationServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Wraps platform location + permission handling.
///
/// **Satu jalur izin saja**: cek & minta izin lewat plugin `geolocator` (bukan
/// `permission_handler`), supaya tidak ada dua sumber yang bisa berbeda hasil.
/// `permission_handler` tinggal dipakai untuk membuka halaman Pengaturan sistem
/// ([openAppSettings]) ketika izin sudah ditolak permanen.
///
/// Izin di tingkat platform tetap harus dideklarasikan di kode native — tanpa itu
/// Android/iOS menolak permintaan **tanpa pernah menampilkan dialog**:
/// - Android: `ACCESS_FINE_LOCATION` + `ACCESS_COARSE_LOCATION` di `AndroidManifest.xml`;
/// - iOS: `NSLocationWhenInUseUsageDescription` di `Info.plist`;
/// - macOS: `NSLocationUsageDescription` + entitlement `personal-information.location`.
/// Dijaga oleh test `test/location_permission_config_test.dart`.
class LocationService {
  Future<LocationPermissionStatus> requestPermission() async =>
      _mapPermission(await Geolocator.requestPermission());

  Future<LocationPermissionStatus> get permissionStatus async =>
      _mapPermission(await Geolocator.checkPermission());

  static LocationPermissionStatus _mapPermission(
    LocationPermission permission,
  ) => switch (permission) {
    LocationPermission.always ||
    LocationPermission.whileInUse => LocationPermissionStatus.granted,
    LocationPermission.deniedForever =>
      LocationPermissionStatus.permanentlyDenied,
    _ => LocationPermissionStatus.denied,
  };

  /// Posisi perangkat saat ini.
  ///
  /// Izin diminta di sini (pola `geolocator`). Tiga kegagalan dibedakan supaya UI
  /// bisa memberi arahan yang tepat: ditolak sekali, ditolak permanen (harus lewat
  /// Pengaturan), atau GPS perangkat dimatikan.
  Future<LocationPoint> getCurrentLocation() async {
    var permission = await permissionStatus;

    // `denied` masih bisa dipulihkan: minta ke pengguna. `deniedForever` tidak.
    if (permission == LocationPermissionStatus.denied) {
      permission = await requestPermission();
    }

    if (permission == LocationPermissionStatus.permanentlyDenied) {
      throw LocationServiceException('Izin lokasi ditolak permanen');
    }
    if (permission != LocationPermissionStatus.granted) {
      throw LocationServiceException('Izin lokasi diperlukan');
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw LocationServiceException('GPS perangkat mati');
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

  /// Stream posisi perangkat untuk pelaporan berkala driver.
  ///
  /// Dipisah dari [getCurrentLocation] supaya pengujian bisa menggantinya tanpa GPS:
  /// `distanceFilter` ([AppConfig.locationMinDistanceMeters]) menahan stream agar tidak
  /// mengirim titik yang praktis sama, sementara throttle waktunya diatur pemanggil (§12
  /// dokumen driver).
  ///
  /// Angka yang sama juga berarti perangkat **tidak** memberi pembacaan selama driver diam;
  /// pelapor lokasi menutup itu lewat satu pembacaan tepat waktu sebelum aksi yang
  /// membutuhkan posisi segar (`DriverLocationReporter.ensureFresh`).
  Stream<Position> positionStream() => Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: AppConfig.locationMinDistanceMeters,
    ),
  );

  Future<void> openAppSettings() => perm.openAppSettings();
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(),
);

/// Lokasi perangkat yang sudah diterjemahkan ke alamat, siap dipakai UI
/// (header beranda menampilkan nama tempatnya).
class CurrentLocation {
  const CurrentLocation({this.place, this.point, this.errorMessage});

  /// Koordinat + alamat lengkap hasil reverse geocode (`place!.label` berisi
  /// nama singkat untuk header, mis. "Cikawao, Bandung").
  final LocationResult? place;

  /// Koordinat mentah perangkat. Tetap terisi walau penerjemahan alamat gagal,
  /// supaya peta bisa berpusat di posisi asli — bukan titik bawaan.
  final LocationPoint? point;

  /// Pesan yang layak ditampilkan ke pengguna (mis. izin lokasi ditolak).
  /// Null kalau kegagalan tidak perlu diberitahukan (GPS/plugin tidak tersedia).
  final String? errorMessage;

  bool get isAvailable => place != null;

  /// Koordinat perangkat kalau sudah diketahui (dari GPS atau hasil geocode).
  /// Null berarti aplikasi benar-benar belum tahu posisi pengguna.
  LocationPoint? get coordinates {
    final raw = point;
    if (raw != null) return raw;

    final resolved = place;
    if (resolved == null) return null;

    return LocationPoint(
      latitude: resolved.latitude,
      longitude: resolved.longitude,
      address: resolved.address,
    );
  }

  /// Nama tempat singkat untuk header; null kalau lokasi tidak tersedia.
  String? get label {
    final resolved = place;
    if (resolved == null) return null;
    return resolved.label ?? _readableLabel(resolved.address);
  }
}

/// **Lokasi saat ini sebagai default aplikasi**: peta beranda berpusat di sini, dan
/// header menampilkan nama tempatnya.
///
/// Satu provider untuk semua layar supaya GPS dibaca **sekali**, bukan sekali di
/// beranda lalu sekali lagi di setiap layar yang dibuka di atasnya. Beranda tetap
/// ter-mount di dalam shell, jadi selama ada layar yang memantau provider ini nilainya
/// di-cache; kalau semua pemantau lepas (mis. setelah `pushReplacement` ke layar
/// order aktif) pembacaan berikutnya dimulai dari awal.
///
/// Tidak pernah melempar error: izin ditolak → [CurrentLocation.errorMessage],
/// GPS/plugin mati → objek kosong ([CurrentLocation.isAvailable] `false`).
final currentLocationProvider = FutureProvider.autoDispose<CurrentLocation>((
  ref,
) async {
  final service = ref.watch(locationServiceProvider);
  final maps = ref.watch(mapServiceProvider);

  LocationPoint? point;

  try {
    point = await service.getCurrentLocation();
    final resolved = await maps.reverseGeocode(
      latitude: point.latitude,
      longitude: point.longitude,
    );

    return CurrentLocation(point: point, place: resolved);
  } on LocationServiceException catch (error) {
    return CurrentLocation(point: point, errorMessage: error.message);
  } catch (_) {
    // GPS terbaca tapi alamatnya gagal diterjemahkan (jaringan/Nominatim):
    // koordinat asli tetap dibawa supaya peta & titik jemput tidak jatuh ke
    // titik bawaan yang salah kota.
    return CurrentLocation(point: point);
  }
});

/// Buang alamat fallback berbentuk koordinat ("-6.91750, 107.61910") supaya
/// header tidak pernah menampilkan angka mentah.
String? _readableLabel(String address) {
  final parts = address.split(',');
  if (parts.length == 2 &&
      double.tryParse(parts.first.trim()) != null &&
      double.tryParse(parts.last.trim()) != null) {
    return null;
  }

  final trimmed = address.trim();
  return trimmed.isEmpty ? null : trimmed;
}
