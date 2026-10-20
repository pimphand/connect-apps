import 'package:flutter/foundation.dart';

/// Centralized environment configuration.
///
/// Values can be overridden per build by using `String.fromEnvironment`:
///
/// ```bash
/// flutter run --dart-define=API_BASE_URL=https://connect-admin.example.workers.dev
/// ```
///
/// API keys and secrets must never be hard-coded or committed.
///
/// Peta memakai Leaflet/OpenStreetMap (`flutter_map`) sehingga **tidak** butuh
/// API key peta apa pun: tidak ada kredensial peta yang perlu disimpan di sini.
/// Keputusan itu diwarisi dari `customer_app` supaya peta driver dan penumpang
/// memakai sumber geometri yang sama dan tidak ada kredensial yang perlu dibagi.
///
/// Aplikasi ini **tidak** punya mode mock: seluruh data order berasal dari API
/// (aturan di `docs/flutter_driver_app_prompt.md` §18 poin 3 — jangan memalsukan
/// data order). Yang tersedia untuk pengujian tanpa backend hanyalah *fake* di
/// dalam test, bukan flag di rilis.
class AppConfig {
  const AppConfig._();

  /// Worker `connect-admin` (Astro + Cloudflare Workers).
  static const String _apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://connect-admin.faisaldwiki69.workers.dev',
  );

  static String get apiBaseUrl => _apiBaseUrl;

  // --- Masuk dengan Google ------------------------------------------------------------
  // Kredensial OAuth diisi per build lewat `--dart-define`, bukan ditulis di kode:
  //
  //   flutter run \
  //     --dart-define=GOOGLE_CLIENT_ID=<android-or-ios-client-id>.apps.googleusercontent.com \
  //     --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>.apps.googleusercontent.com
  //
  // Keduanya boleh kosong — `google_sign_in` akan memakai konfigurasi native
  // (`default_web_client_id` di `google-services.json`, `REVERSED_CLIENT_ID` di
  // `Info.plist`). Panduannya ada di `docs/google_signin.md`.
  static const String _googleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const String _googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  /// Client ID platform aplikasi (Android/iOS); `null` = memakai berkas native.
  static String? get googleClientId => _googleClientId.isEmpty ? null : _googleClientId;

  /// Client ID web — `aud` dari ID token yang diverifikasi server. Daftarkan nilainya di
  /// `GOOGLE_CLIENT_IDS` (Worker) supaya token diterima.
  static String? get googleServerClientId =>
      _googleServerClientId.isEmpty ? null : _googleServerClientId;

  /// Menjadikan alamat media absolut.
  ///
  /// Server kadang mengirim URL penuh (bucket R2 punya alamat publik: `https://…`) dan kadang
  /// jalur relatif (foto dilayani Worker: `/api/v1/driver/me/photo`). Keduanya harus bisa
  /// dimuat tanpa pemanggil tahu yang mana — itulah satu-satunya alasan helper ini ada.
  static String absoluteUrl(String pathOrUrl) =>
      pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')
      ? pathOrUrl
      : '$apiBaseUrl$pathOrUrl';

  static String get appName => 'Connect Driver';

  /// Versi yang ditampilkan di layar Pengaturan.
  ///
  /// Dipegang manual dan dijaga sinkron dengan `version:` di `pubspec.yaml`: satu baris teks
  /// tidak sebanding dengan dependensi `package_info_plus` beserta izin platform yang ikut
  /// terbawa (aturan §18 poin 12 — dependensi baru perlu alasan).
  static const String appVersion = '1.0.0+1';

  /// Versi kontrak kanal realtime yang dipahami app ini (`docs/realtime_channel.md`).
  static const int supportedChannelProtocolVersion = 1;

  /// Interval pengiriman lokasi saat ada order aktif (`docs/flutter_driver_app_prompt.md` §12).
  /// Batas server 240 request/60 detik, jadi 5 detik jauh di bawah batas.
  static const Duration locationReportInterval = Duration(seconds: 5);

  /// Jarak minimum sebelum satu posisi baru dianggap perlu dikirim.
  ///
  /// Nilai ini juga menjadi `distanceFilter` stream GPS (`LocationService.positionStream`, yang
  /// bertipe `int`): perangkat **tidak** memberi pembacaan saat diam, sebesar apa pun jarak ini.
  /// Akibatnya driver yang lama tidak bergerak juga berhenti melapor — lihat
  /// [locationFreshForAction] untuk penanganannya.
  static const int locationMinDistanceMeters = 10;

  /// Usia maksimum laporan posisi terakhir yang masih dianggap layak untuk aksi yang
  /// **memerlukan** posisi segar dari server.
  ///
  /// Saat ini hanya satu aksi seperti itu: menerima order. Server menilai jarak driver ke
  /// titik jemput dari posisi yang **tersimpan** (`checkOfferRadius` di
  /// `admin_api/src/lib/offer-radius.ts`) dan menolaknya dengan `DRIVER_POSITION_STALE` begitu
  /// laporan terakhir lebih tua dari 5 menit — keadaan yang mudah terjadi justru setelah
  /// sebuah order diselesaikan, karena driver berhenti bergerak sementara stream GPS hanya
  /// melapor saat ada gerakan.
  ///
  /// Ambangnya dibuat beberapa kali [locationReportInterval], bukan mendekati batas server:
  /// yang dipakai ACC harus posisi **saat ini** (jaraknya dipakai untuk memutuskan boleh
  /// tidaknya order diambil), dan saat driver bergerak stream sudah melapor tiap ±5 detik
  /// sehingga pemeriksaan ini gratis.
  static const Duration locationFreshForAction = Duration(seconds: 15);

  static bool get isRelease => kReleaseMode;
}
