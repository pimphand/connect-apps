// Uji kanal realtime **memakai klien aplikasi sendiri** terhadap worker sungguhan.
//
// Kenapa terpisah dari `live_api_smoke_test.dart`: uji itu hanya memverifikasi bahwa
// tiketnya diterbitkan (`POST /channel-ticket` → 200), bukan bahwa socket-nya benar-benar
// tersambung. Padahal di aplikasi keduanya jalur berbeda — `WebSocketRealtimeService`
// memakai `dart:io` lewat `web_socket_channel`, dan kegagalan handshake di sana
// **tidak terlihat**: `_connect()` hanya menjadwalkan sambung ulang, layar menampilkan
// \"Menyambung ulang\", dan ikon motor tidak pernah bergerak. Uji ini yang membuat
// kegagalan itu berbunyi.
//
// ```bash
// CONNECT_LIVE_API=1 flutter test test/live_realtime_test.dart
// ```

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/app/config/app_config.dart';
import 'package:connect/core/device/device_info_service.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/core/realtime/ws_realtime_service.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/core/repositories/booking_repository.dart';

void main() {
  final enabled = Platform.environment['CONNECT_LIVE_API'] == '1';

  group('live realtime', () {
    late ApiClient client;
    late HttpBookingRepository booking;

    setUp(() {
      client = ApiClient(
        Dio(
          BaseOptions(
            baseUrl: AppConfig.apiBaseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 25),
            headers: {'Accept': 'application/json'},
          ),
        ),
        tokenStore: TokenStore(const FlutterSecureStorage(), persist: false),
      );

      booking = HttpBookingRepository(client);
    });

    test('kanal order tersambung dan menerima `ready` dengan klien aplikasi', () async {
      final session = await HttpAuthRepository(
        client,
        DeviceInfoService(),
      ).login(email: 'ayu@example.com', password: 'Connect#2026');

      await client.tokenStore.save(
        TokenPair(
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
          expiresAt: DateTime.now().add(Duration(seconds: session.expiresIn)),
        ),
      );

      final history = await booking.getOrderHistory(limit: 5);
      expect(history.items, isNotEmpty, reason: 'butuh minimal satu order milik penumpang uji');

      final order = history.items.first;

      // 1. Tiket — kesalahan di sini selalu terlihat (HTTP), jadi diperiksa terpisah.
      final ticket = await booking.getChannelTicket(order.id);
      expect(ticket.ticket, isNotEmpty);
      expect(ticket.protocolVersion, AppConfig.supportedChannelProtocolVersion);
      // ignore: avoid_print
      print('tiket: ${ticket.url} (protokol ${ticket.protocolVersion}, ${ticket.heartbeatSeconds} dtk)');

      // 2. Socket — inilah bagian yang di perangkat gagal secara senyap.
      final realtime = WebSocketRealtimeService(ticketLoader: booking.getChannelTicket);
      addTearDown(realtime.dispose);

      final events = <OrderChannelEvent>[];
      final states = <RealtimeConnectionState>[];
      final ready = Completer<ChannelReadyEvent>();
      final failure = Completer<String>();

      realtime.events.listen((event) {
        events.add(event);
        if (event is ChannelReadyEvent && !ready.isCompleted) ready.complete(event);
        if (event is ChannelErrorEvent && !failure.isCompleted) failure.complete(event.code);
      });
      realtime.connectionState.listen(states.add);

      await realtime.subscribeToOrder(order.id);

      // 15 dtk: cukup untuk beberapa putaran backoff (1s, 2s, 4s) kalau handshake ditolak.
      final settled = await Future.any<Object?>([
        ready.future,
        failure.future,
        Future<Object?>.delayed(const Duration(seconds: 15), () => null),
      ]);

      // ignore: avoid_print
      print('urutan status koneksi: ${states.map((state) => state.name).join(" → ")}');
      // ignore: avoid_print
      print('event yang diterima: ${events.map((event) => event.runtimeType).join(", ")}');

      expect(
        settled,
        isA<ChannelReadyEvent>(),
        reason:
            'kanal tidak pernah mengirim `ready` — status terakhir: '
            '${states.isEmpty ? "(belum ada)" : states.last.name}',
      );
    });
  }, skip: enabled ? false : 'set CONNECT_LIVE_API=1 untuk menjalankan uji ini');
}
