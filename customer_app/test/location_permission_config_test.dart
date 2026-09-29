// Izin lokasi harus dideklarasikan di kode native, bukan hanya diminta dari Dart.
//
// Tanpa deklarasi itu Android/iOS menolak permintaan lokasi **tanpa pernah
// menampilkan dialog**, sehingga `LocationService.getCurrentLocation()` selalu
// gagal dan peta jatuh ke titik bawaan. Test ini menjaga deklarasinya ada —
// kegagalannya dulu tidak terlihat sama sekali dari sisi Dart.
//
// File dibaca langsung dari disk karena `flutter test` berjalan di akar paket.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) {
  final file = File(path);
  expect(file.existsSync(), isTrue, reason: '$path tidak ditemukan');
  return file.readAsStringSync();
}

void main() {
  group('deklarasi izin lokasi platform', () {
    test('Android: ACCESS_FINE_LOCATION + ACCESS_COARSE_LOCATION', () {
      final manifest = _read('android/app/src/main/AndroidManifest.xml');

      expect(
        manifest,
        contains('android.permission.ACCESS_FINE_LOCATION'),
        reason:
            'geolocator butuh izin lokasi presisi untuk membaca titik jemput',
      );
      expect(manifest, contains('android.permission.ACCESS_COARSE_LOCATION'));
    });

    test('iOS: NSLocationWhenInUseUsageDescription berisi alasan', () {
      final plist = _read('ios/Runner/Info.plist');

      expect(plist, contains('NSLocationWhenInUseUsageDescription'));
      // Apple menolak string kosong; ambil teks di antara key dan penutupnya.
      final description = RegExp(
        r'<key>NSLocationWhenInUseUsageDescription</key>\s*<string>([^<]+)</string>',
      ).firstMatch(plist)?.group(1);

      expect(
        description,
        isNotNull,
        reason: 'kunci izin harus punya <string> penjelasan',
      );
      expect(description!.trim().length, greaterThan(10));
    });

    test('macOS: NSLocationUsageDescription + entitlement lokasi', () {
      final plist = _read('macos/Runner/Info.plist');
      expect(plist, contains('NSLocationUsageDescription'));

      // Aplikasi macOS berjalan di sandbox; tanpa entitlement ini izin lokasi
      // tidak bisa diberikan.
      for (final path in [
        'macos/Runner/DebugProfile.entitlements',
        'macos/Runner/Release.entitlements',
      ]) {
        final entitlements = _read(path);
        expect(
          entitlements,
          contains('com.apple.security.personal-information.location'),
          reason: '$path belum mengizinkan akses lokasi',
        );
      }
    });
  });
}
