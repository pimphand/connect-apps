import 'package:connect_driver/core/device/device_info_service.dart';
import 'package:connect_driver/core/network/api_client.dart';
import 'package:connect_driver/core/network/api_exception.dart';
import 'package:connect_driver/core/network/token_store.dart';
import 'package:connect_driver/core/repositories/driver_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uji asap terhadap worker sungguhan — **opt-in**, tidak jalan di `flutter test` biasa.
///
/// ```bash
/// flutter test test/live_driver_api_smoke_test.dart \
///   --dart-define=CONNECT_LIVE_API=true \
///   --dart-define=API_BASE_URL=https://connect-admin.faisaldwiki69.workers.dev
/// ```
///
/// Akun bawaan adalah driver hasil `db:seed` (`081298765401` / `Connect#2026`); keduanya bisa
/// diganti lewat `--dart-define=CONNECT_DRIVER_PHONE=…` dan `…_PASSWORD=…`.
///
/// Kenapa dipisah dari uji biasa: uji ini menulis ke data dev (status Online driver dan satu
/// laporan posisi), jadi ia harus dijalankan dengan sadar, bukan setiap kali `flutter test`.
/// Urutannya pun disusun supaya berakhir rapi: Online → lapor posisi → baca tawaran & riwayat →
/// **Offline** → logout.
void main() {
  if (!const bool.fromEnvironment('CONNECT_LIVE_API')) {
    test('uji live dilewati', () {}, skip: 'butuh worker; jalankan dengan --dart-define=CONNECT_LIVE_API=true');
    return;
  }

  const phone = String.fromEnvironment(
    'CONNECT_DRIVER_PHONE',
    defaultValue: '081298765401',
  );
  const password = String.fromEnvironment(
    'CONNECT_DRIVER_PASSWORD',
    defaultValue: 'Connect#2026',
  );

  // Koordinat contoh (sekitar Jakarta) — hanya dipakai untuk laporan posisi.
  const lat = -6.1754;
  const lng = 106.8272;

  late DriverRepository repository;

  setUp(() {
    final dio = Dio(
      BaseOptions(
        baseUrl: const String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: 'https://connect-admin.faisaldwiki69.workers.dev',
        ),
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );

    repository = HttpDriverRepository(
      ApiClient(
        dio,
        tokenStore: TokenStore(const FlutterSecureStorage(), persist: false),
      ),
      DeviceInfoService(),
    );
  });

  test('login → me → online → lokasi → tawaran → riwayat → offline → logout', () async {
    final session = await repository.login(phone: phone, password: password);
    expect(session.accessToken, isNotEmpty);
    expect(session.refreshToken, isNotEmpty);
    expect(session.driver.id, isNotEmpty);

    final detail = await repository.me();
    expect(detail.profile.id, session.driver.id);
    expect(detail.profile.phone, isNotEmpty);

    if (!detail.profile.canGoOnline) {
      // Driver dev masih `pending`: uji berhenti di sini, karena endpoint berikutnya memang
      // seharusnya ditolak (409 DRIVER_NOT_ACTIVE) dan bukan kegagalan aplikasi.
      return;
    }

    final online = await repository.setAvailability(isOnline: true, lat: lat, lng: lng);
    expect(online.isOnline, isTrue);

    await repository.reportLocation(lat: lat, lng: lng);

    final offers = await repository.availableOrders(lat: lat, lng: lng);
    // Boleh kosong (tidak ada order di sekitar) — yang penting kontraknya terbaca.
    expect(offers, isNotNull);

    final history = await repository.listOrders(status: null, limit: 2);
    expect(history.items.length, lessThanOrEqualTo(2));

    final offline = await repository.setAvailability(isOnline: false);
    expect(offline.isOnline, isFalse);

    await repository.logout();

    // Setelah logout, token di server sudah dicabut: panggilan berikutnya harus ditolak.
    await expectLater(repository.me(), throwsA(isA<ApiException>()));
  }, timeout: const Timeout(Duration(seconds: 90)));
}
