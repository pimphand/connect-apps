// Integration test klien terhadap worker sungguhan (`connect-admin`).
//
// Dinonaktifkan secara default karena menulis ke database dev:
//
// ```bash
// CONNECT_LIVE_API=1 flutter test test/live_api_smoke_test.dart
// ```
//
// Alur yang diuji sama dengan flow pengguna: login → profil → metode bayar →
// voucher → estimasi tarif → buat order → snapshot track → tiket kanal →
// batalkan order (membersihkan data uji sekaligus memverifikasi endpoint cancel).

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/app/config/app_config.dart';
import 'package:connect/core/device/device_info_service.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/network/api_exception.dart';
import 'package:connect/core/network/idempotency.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/core/repositories/booking_repository.dart';

void main() {
  final enabled = Platform.environment['CONNECT_LIVE_API'] == '1';

  group('live API', () {
    late ApiClient client;
    late HttpAuthRepository auth;
    late HttpBookingRepository booking;
    ApiOrder? order;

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
        // `persist: false` → token hanya di memori; plugin secure storage tidak
        // tersedia di `flutter test`.
        tokenStore: TokenStore(const FlutterSecureStorage(), persist: false),
      );

      auth = HttpAuthRepository(client, DeviceInfoService());
      booking = HttpBookingRepository(client);
    });

    test('login penumpang mengembalikan token', () async {
      final session = await auth.login(
        email: 'ayu@example.com',
        password: 'Connect#2026',
      );

      expect(session.accessToken, isNotEmpty);
      expect(session.refreshToken, isNotEmpty);
      expect(session.user.balance, greaterThanOrEqualTo(0));

      await client.tokenStore.save(
        TokenPair(
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
          expiresAt: DateTime.now().add(Duration(seconds: session.expiresIn)),
        ),
      );

      final profile = await auth.me();
      expect(profile.email, 'ayu@example.com');
    });

    test('estimasi tarif + pembuatan order + pelacakan', () async {
      await auth.login(email: 'ayu@example.com', password: 'Connect#2026').then(
        (session) => client.tokenStore.save(
          TokenPair(
            accessToken: session.accessToken,
            refreshToken: session.refreshToken,
            expiresAt: DateTime.now().add(Duration(seconds: session.expiresIn)),
          ),
        ),
      );

      final methods = await booking.getPaymentMethods();
      expect(methods.map((m) => m.id), contains('cash'));

      final pickup = const ApiLocation(
        address: 'RS Agung, Bandung',
        lat: -6.9175,
        lng: 107.6191,
      );
      final drop = const ApiLocation(
        address: 'Gedung Prima, Bandung',
        lat: -6.9271,
        lng: 107.6330,
      );

      final estimate = await booking.calculateFare(
        pickup: pickup,
        drop: drop,
        serviceType: 'ojek',
      );
      expect(estimate.total, greaterThan(0));
      expect(estimate.distanceMeters, greaterThan(0));

      final vouchers = await booking.getAvailableVouchers(fare: estimate.subtotal);
      expect(vouchers, isA<List<ApiVoucher>>());

      try {
        order = await booking.createOrder(
          pickup: pickup,
          drop: drop,
          serviceType: 'ojek',
          paymentMethod: 'cash',
          idempotencyKey: newIdempotencyKey('smoke'),
        );
      } on Exception catch (error) {
        // Order aktif dari sesi sebelumnya: bersihkan dulu, lalu coba lagi.
        if ('$error'.contains('ACTIVE_ORDER_EXISTS')) {
          // Order baru lahir sebagai `pending` lalu berpindah ke `searching_driver`,
          // jadi cari yang masih berjalan tanpa memfilter statusnya.
          final history = await booking.getOrderHistory(limit: 10);
          final active = history.items.firstWhere(
            (item) =>
                item.status == OrderStatus.pending ||
                item.status == OrderStatus.searchingDriver,
          );

          await booking.cancelOrder(
            orderId: active.id,
            reason: 'Bersihkan data uji otomatis',
            idempotencyKey: newIdempotencyKey('cleanup'),
          );
          order = await booking.createOrder(
            pickup: pickup,
            drop: drop,
            serviceType: 'ojek',
            paymentMethod: 'cash',
            idempotencyKey: newIdempotencyKey('smoke2'),
          );
        } else {
          rethrow;
        }
      }

      final created = order!;
      expect(created.code, startsWith('ORD-'));
      // Server membuat order sebagai `pending` lalu menawarkannya ke driver
      // (`searching_driver`) — kedua status ini berarti "belum ada driver".
      expect(
        created.status,
        anyOf(OrderStatus.pending, OrderStatus.searchingDriver),
      );

      final tracking = await booking.trackOrder(created.id);
      expect(tracking.orderId, created.id);
      // Tanpa driver, geometri rute trip tetap bisa dikirim server.
      expect(tracking.route?.leg, RouteLeg.trip);
      // Snapshot membawa deskripsi kanal; pembaruan setelah ini datang dari kanal, bukan
      // dari permintaan berkala.
      expect(tracking.channel?.protocolVersion, AppConfig.supportedChannelProtocolVersion);

      final ticket = await booking.getChannelTicket(created.id);
      expect(ticket.url, startsWith('ws'));
      expect(ticket.protocolVersion, AppConfig.supportedChannelProtocolVersion);
      expect(ticket.ticket, isNotEmpty);

      // Chat (docs/chat_api.md): riwayat boleh dibaca sejak order dibuat, sedangkan
      // mengirim menunggu ada driver. Yang diuji di sini adalah bentuk responsnya dan
      // `error.code` yang stabil — bukan sekadar "tidak error".
      final chat = await booking.getOrderMessages(created.id);
      expect(chat.items, isEmpty);

      await expectLater(
        booking.sendOrderMessage(created.id, 'Halo, masih ada driver?'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'ORDER_DRIVER_NOT_ASSIGNED',
          ),
        ),
      );

      // Bersihkan: batalkan order uji.
      final cancelled = await booking.cancelOrder(
        orderId: created.id,
        reason: 'Selesai uji otomatis',
        idempotencyKey: newIdempotencyKey('cancel-smoke'),
      );
      expect(cancelled.status, OrderStatus.cancelled);
    });

    test('pendaftaran akun baru langsung mengembalikan sesi', () async {
      // Email & nomor dibuat unik per jalan supaya bisa dijalankan berulang.
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final email = 'uji.$stamp@example.com';
      final phone = '0812${(stamp % 100000000).toString().padLeft(8, '0')}';

      final session = await auth.register(
        name: 'Penumpang Uji',
        email: email,
        phone: phone,
        password: 'Rahasia#2026',
      );

      expect(session.user.email, email);
      expect(session.user.name, 'Penumpang Uji');
      expect(session.accessToken, isNotEmpty);
      expect(session.refreshToken, isNotEmpty);

      // Email yang sama harus ditolak pada percobaan berikutnya.
      await expectLater(
        auth.register(
          name: 'Penumpang Uji',
          email: email,
          phone: phone,
          password: 'Rahasia#2026',
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('riwayat pesanan bisa dibaca dan dipaginasi', () async {
      await auth.login(email: 'ayu@example.com', password: 'Connect#2026').then(
        (session) => client.tokenStore.save(
          TokenPair(
            accessToken: session.accessToken,
            refreshToken: session.refreshToken,
            expiresAt: DateTime.now().add(Duration(seconds: session.expiresIn)),
          ),
        ),
      );

      final page = await booking.getOrderHistory(limit: 5);
      expect(page.items, isNotEmpty);
      expect(page.items.first.code, startsWith('ORD-'));
    });
  }, skip: enabled ? false : 'set CONNECT_LIVE_API=1 untuk menjalankan uji ini');
}
