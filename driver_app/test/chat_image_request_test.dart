// Cara memuat gambar chat harus punya **jalur kedua**.
//
// Regresi yang dijaga: URL absolut dari bucket publik dulu dimuat apa adanya, dan begitu host
// publiknya tidak bisa dibuka dari perangkat, gambar chat berhenti sebagai kotak abu-abu
// "Gambar tidak bisa dimuat" — padahal berkasnya ada di R2 dan endpoint Worker menyajikan objek
// yang sama. Sekarang satu URL absolut membawa jalur cadangan ke endpoint Worker (beserta bearer
// token-nya), sementara jalur relatif dev tetap langsung ke API.
//
// Token sengaja **tidak** ditempelkan pada URL publik/CDN: ia hanya dipakai di jalur cadangan
// yang memang meminta otorisasi.

import 'package:connect_driver/app/config/app_config.dart';
import 'package:connect_driver/core/models/api_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:connect_driver/core/network/api_client.dart';
import 'package:connect_driver/core/network/token_store.dart';
import 'package:connect_driver/features/chat/data/chat_data.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _storage = FlutterSecureStorage();

ApiClient buildClient({String? accessToken}) => ApiClient(
  Dio(BaseOptions(baseUrl: 'https://api.test')),
  tokenStore: TokenStore(
    _storage,
    accessToken: accessToken,
    persist: false,
  ),
);

ApiChatMessage imageMessage(String url) => ApiChatMessage(
  id: 'msg_1',
  orderId: 'ord_1',
  senderRole: ChatSenderRole.customer,
  body: '',
  image: ApiChatImage(url: url, mime: 'image/webp', width: 4, height: 4, bytes: 32),
  createdAt: DateTime.utc(2026, 9, 30),
);

void main() {
  test('URL absolut dari bucket publik punya jalur cadangan ke endpoint Worker', () {
    const url = 'https://pub-abc123.r2.dev/chat/ord_1/gambar.webp';

    final request = resolveChatImage(
      buildClient(accessToken: 'tok_1'),
      url,
      orderId: 'ord_1',
      messageId: 'msg_1',
    );

    expect(request.url, url);
    // Token tidak ikut ke CDN...
    expect(request.headers, isNull);
    // ...tapi jalur cadangannya endpoint Worker yang memang butuh otorisasi.
    expect(
      request.fallbackUrl,
      '${AppConfig.apiBaseUrl}/api/v1/orders/ord_1/messages/msg_1/image',
    );
    expect(request.fallbackHeaders, {'Authorization': 'Bearer tok_1'});
  });

  test('tanpa id pesan/order tidak ada jalur cadangan yang bisa dibentuk', () {
    final request = resolveChatImage(
      buildClient(accessToken: 'tok_1'),
      'https://pub-abc123.r2.dev/chat/ord_1/gambar.webp',
    );

    expect(request.fallbackUrl, isNull);
  });

  test('jalur relatif dev langsung ke API dan memakai bearer token', () {
    final request = resolveChatImage(
      buildClient(accessToken: 'tok_1'),
      '/api/v1/orders/ord_1/messages/msg_1/image',
      orderId: 'ord_1',
      messageId: 'msg_1',
    );

    expect(request.url, '${AppConfig.apiBaseUrl}/api/v1/orders/ord_1/messages/msg_1/image');
    expect(request.headers, {'Authorization': 'Bearer tok_1'});
    // Jalur relatif sudah endpoint Worker-nya sendiri; tidak perlu cadangan kedua.
    expect(request.fallbackUrl, isNull);
  });

  test('data: URI dimuat dari memori, tanpa jaringan', () {
    const url = 'data:image/png;base64,iVBORw0KGgo=';

    final request = resolveChatImage(
      buildClient(accessToken: 'tok_1'),
      url,
      orderId: 'ord_1',
      messageId: 'msg_1',
    );

    expect(request.url, url);
    expect(request.headers, isNull);
    expect(request.fallbackUrl, isNull);
  });

  test('sesi tanpa token tetap bisa menyiapkan permintaan (tanpa header)', () {
    final request = resolveChatImage(
      buildClient(),
      '/api/v1/orders/ord_1/messages/msg_1/image',
    );

    expect(request.headers, isNull);
  });

  test('provider menyusun jalur cadangan dari pesan yang memuat gambar', () {
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(buildClient(accessToken: 'tok_1')),
      ],
    );
    addTearDown(container.dispose);

    final request = container.read(chatImageRequestProvider)(
      imageMessage('https://pub-abc123.r2.dev/chat/ord_1/gambar.webp'),
    );

    expect(request.url, 'https://pub-abc123.r2.dev/chat/ord_1/gambar.webp');
    expect(
      request.fallbackUrl,
      '${AppConfig.apiBaseUrl}/api/v1/orders/ord_1/messages/msg_1/image',
    );
    expect(request.fallbackHeaders, {'Authorization': 'Bearer tok_1'});
  });
}
