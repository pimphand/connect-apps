// Ikon aplikasi penumpang harus sama dengan aplikasi driver (brand Connect), bukan ikon
// bawaan template Flutter.
//
// Regresi yang dijaga: berkas ikon mudah tergantikan tanpa terlihat — template Flutter
// membawa ikon default yang tetap "berhasil" dibangun, dan ukuran yang salah pada tiap
// kerapatan Android juga tidak pernah muncul sebagai galat. Test ini mengunci ukuran yang
// diminta tiap platform, sama seperti `app_icon_config_test` di `driver_app`.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:connect/core/maps/map_markers.dart';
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
  // `rootBundle` baru terisi setelah binding uji disiapkan — tanpa ini, uji aset di bawah gagal
  // dengan "Binding has not yet been initialized", bukan dengan alasan yang sebenarnya.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ikon launcher Android ada di tiap kerapatan dengan ukuran yang diminta', () {
    for (final entry in _androidIcons.entries) {
      final file = File('android/app/src/main/res/${entry.key}/ic_launcher.png');
      expect(file.existsSync(), isTrue, reason: '${file.path} tidak ada');

      final size = pngSize(file.readAsBytesSync());
      expect(size.width, entry.value, reason: '${file.path} lebarnya salah');
      expect(size.height, entry.value, reason: '${file.path} tingginya salah');
    }
  });

  test('ikon aplikasi iOS & macOS ada dengan ukuran yang benar', () {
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

  test('versi simbol brand ada dan persegi — sumber ikon aplikasi', () {
    final mark = File('brand/logo_mark.png');
    expect(mark.existsSync(), isTrue, reason: 'brand/logo_mark.png tidak ada');

    final size = pngSize(mark.readAsBytesSync());
    expect(size.width, size.height);
    expect(size.width, 1024);
  });

  test('logo brand terdaftar sebagai aset dan bisa didekode', () async {
    // Layar "Tentang aplikasi" menggambar logo ini. Jalur aset yang salah ketik tidak muncul
    // sebagai galat kompilasi — `Image.asset` baru mengeluh ("Unable to load asset") saat
    // layarnya dibuka.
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
}
