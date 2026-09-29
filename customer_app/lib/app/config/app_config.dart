import 'package:flutter/foundation.dart';

/// Centralized environment configuration.
///
/// Values can be overridden per build by using `String.fromEnvironment`:
///
/// ```bash
/// flutter run --dart-define=API_BASE_URL=https://connect-admin.example.workers.dev
/// flutter run --dart-define=USE_MOCK_REPOSITORY=true   # jalan tanpa backend
/// ```
///
/// API keys and secrets must never be hard-coded or committed.
///
/// Peta memakai Leaflet/OpenStreetMap (`flutter_map`) sehingga **tidak** butuh
/// API key peta apa pun: tidak ada kredensial peta yang perlu disimpan di sini.
class AppConfig {
  const AppConfig._();

  /// Worker `connect-admin` (Astro + Cloudflare Workers).
  static const String _apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://connect-admin.faisaldwiki69.workers.dev',
  );

  /// `true` = seluruh repository memakai data contoh di dalam app (tanpa jaringan).
  static const bool _useMockRepository = bool.fromEnvironment(
    'USE_MOCK_REPOSITORY',
    defaultValue: false,
  );

  static String get apiBaseUrl => _apiBaseUrl;

  static bool get useMockRepository => _useMockRepository;

  static String get appName => 'Connect';

  /// Versi kontrak kanal realtime yang dipahami app ini (`docs/realtime_channel.md`).
  static const int supportedChannelProtocolVersion = 1;

  static bool get isRelease => kReleaseMode;
}
