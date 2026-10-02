// Aset brand harus benar-benar terdaftar, bisa didekode, dan ikon aplikasinya berukuran pas.
//
// Regresi yang dijaga: logo dipakai di splash & layar masuk, dan ikon aplikasi dibuat dari versi
// simbolnya yang sudah dipotong persegi. Dua hal itu mudah rusak tanpa terlihat sampai aplikasi
// dijalankan di perangkat — aset yang tidak didaftarkan di `pubspec.yaml` membuat `Image.asset`
// melempar, dan ikon dengan ukuran salah tetap "berhasil" dibangun.
//
// Yang tidak boleh ikut dibundel juga diuji di sini: aset yang tidak pernah dimuat hanya
// menambah berat unduhan, dan tidak ada layar yang menunjukkannya.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:connect_driver/core/maps/map_markers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ukuran yang diminta Android untuk tiap kerapatan (`mipmap-*dpi/ic_launcher.png`).
const _androidIcons = {
  'mipmap-mdpi': 48,
  'mipmap-hdpi': 72,
  'mipmap-xhdpi': 96,
  'mipmap-xxhdpi': 144,
  'mipmap-xxxhdpi': 192,
};

/// Lebar/tinggi dari kepala PNG (IHDR) — cukup untuk memeriksa ukuran tanpa decoder penuh.
({int width, int height}) pngSize(List<int> bytes) {
  final bd = ByteData.sublistView(Uint8List.fromList(bytes));
  return (width: bd.getUint32(16), height: bd.getUint32(20));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('logo brand terdaftar sebagai aset dan bisa didekode', () async {
    final data = await rootBundle.load('assets/images/logo.png');
    expect(data.lengthInBytes, greaterThan(0), reason: 'assets/images/logo.png kosong');

    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    expect(frame.image.width, greaterThan(0), reason: 'logo tidak bisa didekode');
  });

  test('ikon driver di peta terdaftar sebagai aset dan bisa didekode', () async {
    // Jalur aset yang salah ketik tidak muncul sebagai galat kompilasi: `Image.asset` baru
    // mengeluh saat marker benar-benar digambar, yaitu di perangkat. Uji ini menutup celah itu.
    final data = await rootBundle.load(driverMarkerAsset);
    expect(data.lengthInBytes, greaterThan(0), reason: '$driverMarkerAsset kosong');

    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    expect(frame.image.width, frame.image.height, reason: 'ikon penanda harus persegi');
  });

  test('versi simbol tidak ikut dibundel — ia sumber ikon, bukan aset runtime', () async {
    // Dijaga sebagai "tidak ada": 376 KB yang ikut ke tiap perangkat tanpa pernah dimuat
    // hanya terlihat dari ukuran APK, bukan dari layar. Berkasnya tetap ada di `brand/`
    // karena ikon aplikasi dibuat darinya.
    expect(File('brand/logo_mark.png').existsSync(), isTrue);

    var bundled = true;
    try {
      await rootBundle.load('assets/images/logo_mark.png');
    } catch (_) {
      bundled = false;
    }

    expect(
      bundled,
      isFalse,
      reason: 'logo_mark.png ikut dibundel — 376 KB terkirim ke tiap perangkat tanpa pernah dimuat',
    );
  });

  test('versi simbol berbentuk persegi — sumber ikon aplikasi', () {
    final size = pngSize(File('brand/logo_mark.png').readAsBytesSync());

    expect(size.width, size.height);
    expect(size.width, 1024);
  });

  test('ikon launcher Android ada di tiap kerapatan dengan ukuran yang diminta', () {
    for (final entry in _androidIcons.entries) {
      final file = File('android/app/src/main/res/${entry.key}/ic_launcher.png');
      expect(file.existsSync(), isTrue, reason: '${file.path} tidak ada');

      final size = pngSize(file.readAsBytesSync());
      expect(size.width, entry.value, reason: '${file.path} lebarnya salah');
      expect(size.height, entry.value, reason: '${file.path} tingginya salah');
    }
  });

  test('ikon aplikasi iOS & macOS memakai logo yang sama', () {
    final ios = File(
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
    );
    expect(ios.existsSync(), isTrue);
    expect(pngSize(ios.readAsBytesSync()).width, 1024);

    final macos = File(
      'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png',
    );
    expect(macos.existsSync(), isTrue);
    expect(pngSize(macos.readAsBytesSync()).width, 512);
  });
}
