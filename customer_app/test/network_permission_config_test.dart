// Izin jaringan harus dideklarasikan di manifest `main`, bukan hanya `debug`/`profile`.
//
// Template Flutter hanya menaruh INTERNET di manifest `debug` dan `profile` (untuk hot
// reload), sehingga build rilis tidak punya izin jaringan sama sekali: semua request Dio
// gagal sebagai `connectionError` dan UI menampilkan "Tidak ada koneksi internet" padahal
// perangkat tersambung. Test ini menjaga deklarasinya tetap ada di manifest utama.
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
  group('deklarasi izin jaringan platform', () {
    test('Android: INTERNET ada di manifest main (berlaku untuk rilis)', () {
      final manifest = _read('android/app/src/main/AndroidManifest.xml');

      expect(
        manifest,
        contains('android.permission.INTERNET'),
        reason:
            'tanpa ini build rilis tidak bisa memanggil API, peta, maupun kanal realtime',
      );
    });
  });
}
