// Izin jaringan, lokasi, dan notifikasi harus ada di manifest `main`.
//
// Template Flutter hanya menaruh INTERNET di manifest `debug`/`profile`, jadi build rilis
// tidak mewarisinya: API, peta, dan dompet gagal seolah tidak ada internet. FCM tetap
// menerima pesan tanpa POST_NOTIFICATIONS, tetapi Android 13+ membuang notifikasinya
// tanpa galat; RECEIVE_BOOT_COMPLETED menjaga notifikasi tetap sampai setelah perangkat
// di-restart. Test ini menjaga deklarasinya tidak hilang saat template diperbarui.
//
// Ikon kecil notifikasi juga dijaga di sini: meta-data `default_notification_icon` yang
// menunjuk ke drawable siluet logo brand harus ada **dan** berkasnya benar-benar ada -
// resource yang hilang membuat FCM diam-diam memakai ikon launcher, tanpa galat apa pun.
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
  group('deklarasi izin notifikasi & jaringan platform', () {
    test('Android: jaringan, lokasi, notifikasi ada di manifest main', () {
      final manifest = _read('android/app/src/main/AndroidManifest.xml');

      for (final permission in const [
        'android.permission.INTERNET',
        'android.permission.ACCESS_FINE_LOCATION',
        'android.permission.ACCESS_COARSE_LOCATION',
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.RECEIVE_BOOT_COMPLETED',
      ]) {
        expect(
          manifest,
          contains(permission),
          reason: '$permission belum dideklarasikan di manifest main',
        );
      }
    });

    test('Android: ikon notifikasi dideklarasikan dan berkasnya ada', () {
      final manifest = _read('android/app/src/main/AndroidManifest.xml');

      expect(
        manifest,
        contains('com.google.firebase.messaging.default_notification_icon'),
        reason: 'meta-data ikon notifikasi default belum dideklarasikan',
      );
      expect(
        manifest,
        contains('@drawable/ic_notification'),
        reason: 'meta-data tidak menunjuk ke drawable siluet logo',
      );

      // Deklarasi saja tidak cukup: resource yang tidak ada tidak menggagalkan build dan
      // tidak menimbulkan galat saat notifikasi muncul - hanya ikonnya yang salah.
      final drawable = File('android/app/src/main/res/drawable/ic_notification.png');
      expect(drawable.existsSync(), isTrue, reason: '${drawable.path} tidak ditemukan');
      expect(drawable.lengthSync(), greaterThan(0), reason: 'drawable ikon notifikasi kosong');
    });
  });
}
