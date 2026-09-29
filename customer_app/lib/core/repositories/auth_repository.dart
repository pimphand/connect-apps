import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import '../data/mock_auth_repository.dart';
import '../models/api_models.dart';
import '../network/api_client.dart';

/// Akses autentikasi penumpang (`/api/v1/auth/*`, `/api/v1/me`).
abstract class AuthRepository {
  Future<ApiAuthSession> login({required String email, required String password});

  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  });

  Future<ApiCustomerProfile> me();

  Future<void> logout();
}

class HttpAuthRepository implements AuthRepository {
  HttpAuthRepository(this._client);

  final ApiClient _client;

  @override
  Future<ApiAuthSession> login({required String email, required String password}) async {
    final json = await _client.postJson(
      '/api/v1/auth/login',
      body: {'email': email.trim(), 'password': password},
    );

    return ApiAuthSession.fromJson(json);
  }

  @override
  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    final json = await _client.postJson(
      '/api/v1/auth/register',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'password': password,
      },
    );

    return ApiAuthSession.fromJson(json);
  }

  @override
  Future<ApiCustomerProfile> me() async {
    final json = await _client.getJson('/api/v1/me');
    return ApiCustomerProfile.fromJson(json);
  }

  @override
  Future<void> logout() async {
    // Endpoint logout mencabut refresh token di server; kegagalannya tidak boleh
    // menghalangi pengguna keluar dari app (sesi lokal tetap dihapus di controller).
    try {
      await _client.postVoid('/api/v1/auth/logout');
    } catch (_) {
      // diabaikan dengan sengaja
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (AppConfig.useMockRepository) return MockAuthRepository();
  return HttpAuthRepository(ref.watch(apiClientProvider));
});
