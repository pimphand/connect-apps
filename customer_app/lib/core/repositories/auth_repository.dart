import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import '../data/mock_auth_repository.dart';
import '../device/device_info_service.dart';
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

  /// Mengubah nama & telepon penumpang; email adalah identitas masuk dan tidak diubah di sini.
  Future<ApiCustomerProfile> updateProfile({required String name, required String phone});

  /// Mendaftarkan/menyegarkan token perangkat untuk notifikasi push (`POST /api/v1/devices`).
  ///
  /// Idempoten di server (upsert pada token), jadi memanggilnya ulang hanya menyegarkan
  /// `last_seen_at` — bukan membuat baris baru.
  Future<void> registerDevice({required String token, required String platform});

  /// Melupakan perangkat saat penumpang keluar (`DELETE /api/v1/devices`).
  Future<void> forgetDevice({required String token});

  Future<void> logout();
}

class HttpAuthRepository implements AuthRepository {
  HttpAuthRepository(this._client, this._devices);

  final ApiClient _client;
  final DeviceInfoService _devices;

  @override
  Future<ApiAuthSession> login({required String email, required String password}) async {
    // Info perangkat menemani login untuk audit (ip diisi server dari header).
    final device = await _devices.collect();

    final json = await _client.postJson(
      '/api/v1/auth/login',
      body: {'email': email.trim(), 'password': password, 'device': device},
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
  Future<ApiCustomerProfile> updateProfile({required String name, required String phone}) async {
    // Server membalas profil terbaru, jadi layar cukup memakai respons ini — tidak ada
    // permintaan kedua hanya untuk menampilkan hasil simpanan.
    final json = await _client.patchJson(
      '/api/v1/me',
      body: {'name': name.trim(), 'phone': phone.trim()},
    );

    return ApiCustomerProfile.fromJson(json);
  }

  @override
  Future<void> registerDevice({required String token, required String platform}) async {
    // Balasannya hanya `{ registered: true }` — pendaftaran tidak mengubah apa pun yang
    // ditampilkan aplikasi, jadi tidak ada model yang perlu dibuat dari responsnya.
    await _client.postJson(
      '/api/v1/devices',
      body: {'token': token, 'platform': platform},
    );
  }

  @override
  Future<void> forgetDevice({required String token}) async {
    await _client.deleteJson('/api/v1/devices', body: {'token': token});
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
  return HttpAuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(deviceInfoServiceProvider),
  );
});
