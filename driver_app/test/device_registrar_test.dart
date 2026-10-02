// Pendaftaran perangkat untuk notifikasi push.
//
// Ini titik yang paling mudah rusak tanpa terlihat: kalau tokennya tidak pernah terkirim ke
// server, tidak ada galat di mana pun — yang terjadi hanyalah notifikasi yang tidak pernah
// muncul, dan penyebabnya baru ketahuan dari tabel `driver_devices` yang kosong.

import 'dart:async';

import 'package:connect_driver/core/device/device_info_service.dart';
import 'package:connect_driver/core/network/api_client.dart';
import 'package:connect_driver/core/network/token_store.dart';
import 'package:connect_driver/core/notifications/device_registrar.dart';
import 'package:connect_driver/core/notifications/device_token_source.dart';
import 'package:connect_driver/core/repositories/driver_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_api.dart';

/// Sumber token tiruan: token tetap, rotasi dipicu sendiri oleh uji.
class _FakeTokenSource implements DeviceTokenSource {
  _FakeTokenSource({this.value = 'tok_1'});

  String? value;
  final _refresh = StreamController<void>.broadcast();

  @override
  String get platform => 'android';

  @override
  Future<String?> token() async => value;

  @override
  Stream<void> get tokenRefresh => _refresh.stream;

  void rotateTo(String next) {
    value = next;
    _refresh.add(null);
  }

  Future<void> close() => _refresh.close();
}

void main() {
  late FakeHttpClientAdapter adapter;

  HttpDriverRepository buildRepository() {
    adapter = FakeHttpClientAdapter((_) async => envelopeBody({'registered': true}));

    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = adapter;

    return HttpDriverRepository(
      ApiClient(
        dio,
        tokenStore: TokenStore(
          const FlutterSecureStorage(),
          accessToken: 'access',
          persist: false,
        ),
      ),
      DeviceInfoService(),
    );
  }

  test('register mengirim token dan platform ke /driver/devices', () async {
    final source = _FakeTokenSource();
    addTearDown(source.close);
    final registrar = DeviceRegistrar(buildRepository(), source);

    await registrar.register();

    expect(adapter.lastRequest.path, '/api/v1/driver/devices');
    expect(adapter.lastRequest.method, 'POST');
    expect(adapter.lastRequest.data, {'token': 'tok_1', 'platform': 'android'});
  });

  test('rotasi token didaftarkan ulang tanpa menunggu masuk lagi', () async {
    final source = _FakeTokenSource();
    addTearDown(source.close);
    final registrar = DeviceRegistrar(buildRepository(), source);

    await registrar.register();
    source.rotateTo('tok_2');

    // Pengiriman ulangnya `unawaited` di dalam `register()`, jadi antrean event perlu
    // dikosongkan sebelum permintaannya benar-benar sampai ke adapter.
    await pumpEventQueue();

    expect(adapter.lastRequest.data, {'token': 'tok_2', 'platform': 'android'});
  });

  test('tanpa token tidak ada permintaan yang dikirim', () async {
    final source = _FakeTokenSource(value: null);
    addTearDown(source.close);
    final registrar = DeviceRegistrar(buildRepository(), source);

    await registrar.register();

    // `null` berarti "tidak ada yang perlu didaftarkan" — bukan kesalahan, jadi tidak boleh
    // menghasilkan permintaan dengan token kosong (server akan menolaknya sebagai data tidak
    // valid, dan kegagalan itu tidak akan terlihat di mana pun).
    expect(adapter.requests, isEmpty);
  });

  test('forget mencabut token yang sama, bukan seluruh perangkat driver', () async {
    final source = _FakeTokenSource();
    addTearDown(source.close);
    final registrar = DeviceRegistrar(buildRepository(), source);

    await registrar.register();
    await registrar.forget();

    expect(adapter.lastRequest.path, '/api/v1/driver/devices');
    expect(adapter.lastRequest.method, 'DELETE');
    expect(adapter.lastRequest.data, {'token': 'tok_1'});
  });
}
