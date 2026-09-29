import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../storage/storage.dart';

/// Pasangan token sesi penumpang dari `POST /api/v1/auth/login`.
class TokenPair {
  const TokenPair({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
}

/// Menyimpan token di secure storage **dan** di memori.
///
/// Interceptor Dio butuh akses token secara sinkron di setiap request, jadi nilai
/// terakhir di-cache di field; secure storage tetap sumber kebenaran saat app dibuka.
class TokenStore {
  /// [accessToken]/[refreshToken] dan [persist] hanya dipakai pengujian, supaya test
  /// tidak perlu menyentuh secure storage (plugin platform tidak tersedia di
  /// `flutter test`). `persist: false` membuat token hidup di memori saja.
  TokenStore(
    this._storage, {
    String? accessToken,
    String? refreshToken,
    bool persist = true,
  }) {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _persist = persist;
  }

  final FlutterSecureStorage _storage;

  /// `false` = token hanya di memori (dipakai pengujian).
  late final bool _persist;

  static const _accessKey = 'connect_access_token';
  static const _refreshKey = 'connect_refresh_token';
  static const _expiresKey = 'connect_token_expires_at';

  String? _accessToken;
  String? _refreshToken;


  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;
  bool get hasToken => _accessToken != null && _accessToken!.isNotEmpty;

  /// Dipanggil sekali saat startup, sebelum app dibangun.
  Future<void> load() async {
    _accessToken = await _storage.read(key: _accessKey);
    _refreshToken = await _storage.read(key: _refreshKey);
  }

  Future<void> save(TokenPair pair) async {
    _accessToken = pair.accessToken;
    _refreshToken = pair.refreshToken;

    if (!_persist) return;

    await _storage.write(key: _accessKey, value: pair.accessToken);
    await _storage.write(key: _refreshKey, value: pair.refreshToken);
    await _storage.write(key: _expiresKey, value: pair.expiresAt.toIso8601String());
  }

  Future<void> clear() async {
    _accessToken = null;
    _refreshToken = null;

    if (!_persist) return;

    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _expiresKey);
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) {
  return TokenStore(ref.watch(secureStorageProvider));
});
