import 'package:flutter/foundation.dart';

/// Centralized environment configuration.
///
/// Values can be overridden per build by using `String.fromEnvironment`.
/// API keys and secrets must never be hard-coded or committed.
class AppConfig {
  const AppConfig._();

  static const String _apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.example.com',
  );

  static const String _googleMapsApiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: '',
  );

  static const bool _useMockRepository = bool.fromEnvironment(
    'USE_MOCK_REPOSITORY',
    defaultValue: true,
  );

  static String get apiBaseUrl => _apiBaseUrl;

  static String get googleMapsApiKey => _googleMapsApiKey;

  static bool get useMockRepository => _useMockRepository;

  static String get appName => 'Connect';

  static bool get isRelease => kReleaseMode;
}
