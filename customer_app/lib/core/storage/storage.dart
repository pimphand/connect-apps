import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local preferences storage (non-sensitive data).
final preferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('preferencesProvider must be overridden in main');
});

/// Secure storage for tokens and other sensitive data.
final secureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

/// Simple key-value abstraction over [SharedPreferences].
class LocalStorage {
  LocalStorage(this._prefs);

  final SharedPreferences _prefs;

  String? getString(String key) => _prefs.getString(key);

  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  Future<void> remove(String key) => _prefs.remove(key);

  bool? getBool(String key) => _prefs.getBool(key);

  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);
}

final localStorageProvider = Provider<LocalStorage>((ref) {
  final prefs = ref.watch(preferencesProvider);
  return LocalStorage(prefs);
});
