import 'package:connect_driver/core/device/device_info_service.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:connect_driver/core/network/api_client.dart';
import 'package:connect_driver/core/network/api_exception.dart';
import 'package:connect_driver/core/network/token_store.dart';
import 'package:connect_driver/core/repositories/driver_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_api.dart';

/// Pengujian `HttpDriverRepository` pada lapisan HTTP-nya (§18 poin 11).
///
/// Yang diperiksa adalah kontrak yang tidak terlihat dari model: path, metode, parameter
/// query, dan penanganan `error.code`. Semuanya titik yang paling mudah salah tanpa disadari
/// karena UI tetap tampak benar walaupun pathnya keliru.
void main() {
  late FakeHttpClientAdapter adapter;

  HttpDriverRepository build(
    Future<ResponseBody> Function(RequestOptions options) responder, {
    String? accessToken,
  }) {
    adapter = FakeHttpClientAdapter(responder);

    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = adapter;

    return HttpDriverRepository(
      ApiClient(
        dio,
        tokenStore: TokenStore(
          const FlutterSecureStorage(),
          accessToken: accessToken,
          persist: false,
        ),
      ),
      DeviceInfoService(),
    );
  }

  test('login mengirim telepon + kata sandi dan membaca sesi driver', () async {
    final repository = build(
      (_) async => envelopeBody({
        'driver': {'id': 'drv_1', 'name': 'Budi', 'status': 'active'},
        'access_token': 'access',
        'refresh_token': 'refresh',
        'expires_in': 900,
      }),
    );

    final session = await repository.login(
      phone: ' 081234567890 ',
      password: 'rahasia123',
    );

    expect(adapter.lastRequest.path, '/api/v1/driver/auth/login');
    expect(adapter.lastRequest.method, 'POST');
    expect(adapter.lastRequest.data, {
      // Spasi di sekitar nomor dibuang sebelum dikirim.
      'phone': '081234567890',
      'password': 'rahasia123',
      // Info perangkat dikirim untuk audit; di `flutter test` plugin platform tidak
      // tersedia sehingga map-nya kosong, bukan hilang.
      'device': <String, dynamic>{},
    });
    expect(session.driver.id, 'drv_1');
    expect(session.accessToken, 'access');
  });

  test('token yang tersimpan dipasang sebagai bearer di setiap permintaan', () async {
    final repository = build(
      (_) async => envelopeBody({'id': 'drv_1', 'name': 'Budi'}),
      accessToken: 'token-abc',
    );

    await repository.me();

    expect(adapter.lastRequest.headers['Authorization'], 'Bearer token-abc');
  });

  test('setAvailability mengirim is_online + posisi awal', () async {
    final repository = build(
      (_) async => envelopeBody({'id': 'drv_1', 'is_online': true, 'status': 'active'}),
    );

    final profile = await repository.setAvailability(
      isOnline: true,
      lat: -6.9175,
      lng: 107.6191,
    );

    expect(adapter.lastRequest.path, '/api/v1/driver/availability');
    expect(adapter.lastRequest.data, {
      'is_online': true,
      'lat': -6.9175,
      'lng': 107.6191,
    });
    expect(profile.isOnline, isTrue);
  });

  test('setAvailability tanpa posisi tidak mengirim lat/lng', () async {
    final repository = build(
      (_) async => envelopeBody({'id': 'drv_1', 'is_online': false}),
    );

    await repository.setAvailability(isOnline: false);

    expect(adapter.lastRequest.data, {'is_online': false});
  });

  test('reportLocation memakai POST /driver/location dan menerima 204', () async {
    final repository = build((_) async => ResponseBody.fromString('', 204));

    await repository.reportLocation(lat: -6.9, lng: 107.6);

    expect(adapter.lastRequest.path, '/api/v1/driver/location');
    expect(adapter.lastRequest.method, 'POST');
  });

  test('availableOrders mengirim radius + limit dan membuang layanan tak dikenal', () async {
    final repository = build(
      (_) async => envelopeBody([
        {
          'id': 'ord_1',
          'code': 'ORD-1',
          'status': 'searching_driver',
          'service_type': 'ojek',
          'total': 18000,
          'distance_meters': 4200,
        },
        {
          'id': 'ord_2',
          'code': 'ORD-2',
          'status': 'searching_driver',
          'service_type': 'car',
          'total': 30000,
        },
        {
          'id': 'ord_3',
          'code': 'ORD-3',
          'status': 'searching_driver',
          'service_type': 'pesawat',
          'total': 90000,
        },
      ]),
    );

    final offers = await repository.availableOrders(lat: -6.9, lng: 107.6);

    expect(adapter.lastRequest.path, '/api/v1/driver/orders/available');
    expect(adapter.lastRequest.queryParameters['lat'], -6.9);
    expect(adapter.lastRequest.queryParameters['lng'], 107.6);
    // Radius tidak dikirim klien: server memakai pengaturan dashboard yang berlaku.
    expect(adapter.lastRequest.queryParameters.containsKey('radius_meters'), isFalse);
    expect(adapter.lastRequest.queryParameters['limit'], 20);

    // Motor dan mobil diterima; layanan yang tidak dikenal dibuang.
    expect(offers.map((offer) => offer.id), ['ord_1', 'ord_2']);
  });

  test('listOrders memetakan status ke kabel dan membaca kursor', () async {
    final repository = build(
      (_) async => envelopeBody(
        [
          {
            'id': 'ord_9',
            'code': 'ORD-9',
            'status': 'completed',
            'service_type': 'ojek',
            'pickup': {'address': 'A', 'lat': -6.9, 'lng': 107.6},
            'drop': {'address': 'B', 'lat': -6.8, 'lng': 107.7},
          },
        ],
        meta: {'has_more': true, 'next_cursor': 'cursor-2'},
      ),
    );

    final page = await repository.listOrders(
      status: OrderStatus.completed,
      cursor: 'cursor-1',
    );

    expect(adapter.lastRequest.path, '/api/v1/driver/orders');
    expect(adapter.lastRequest.queryParameters['status'], 'completed');
    expect(adapter.lastRequest.queryParameters['cursor'], 'cursor-1');
    expect(page.items.single.status, OrderStatus.completed);
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, 'cursor-2');
  });

  test('listOrders tanpa filter tidak mengirim parameter status', () async {
    final repository = build((_) async => envelopeBody(const []));

    await repository.listOrders();

    expect(adapter.lastRequest.queryParameters.containsKey('status'), isFalse);
  });

  test('aksi order memakai POST tanpa body dan mengembalikan OrderDetailDTO', () async {
    final repository = build(
      (_) async => envelopeBody({
        'id': 'ord_1',
        'code': 'ORD-1',
        'status': 'driver_arriving',
        'service_type': 'ojek',
        'pickup': {'address': 'A', 'lat': -6.9, 'lng': 107.6},
        'drop': {'address': 'B', 'lat': -6.8, 'lng': 107.7},
        'timeline': [
          {
            'id': 'evt_1',
            'to_status': 'driver_arriving',
            'actor_type': 'driver',
            'actor_name': 'Budi',
            'created_at': '2026-09-30T10:00:00.000Z',
          },
        ],
      }),
    );

    final order = await repository.markArriving('ord_1');

    expect(adapter.lastRequest.path, '/api/v1/orders/ord_1/arriving');
    expect(adapter.lastRequest.method, 'POST');
    // Transisi dijaga state machine server, bukan kunci idempotensi.
    expect(adapter.lastRequest.headers.containsKey('Idempotency-Key'), isFalse);
    expect(order.status, OrderStatus.driverArriving);
    expect(order.timeline.single.actorName, 'Budi');
  });

  test('409 ORDER_INVALID_STATUS menjadi ApiException dengan kode bisnis', () async {
    final repository = build(
      (_) async => errorBody(
        409,
        code: 'ORDER_INVALID_STATUS',
        message: 'Status order tidak sesuai',
      ),
    );

    await expectLater(
      repository.pickupComplete('ord_1'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', 'ORDER_INVALID_STATUS')
            .having((error) => error.statusCode, 'statusCode', 409)
            .having((error) => error.isBusinessError, 'isBusinessError', isTrue),
      ),
    );
  });

  test('429 login membawa detail retry_after_seconds', () async {
    final repository = build(
      (_) async => errorBody(
        429,
        code: 'RATE_LIMITED',
        message: 'Terlalu banyak permintaan',
        details: {'retry_after_seconds': 30},
      ),
    );

    await expectLater(
      repository.login(phone: '081234567890', password: 'rahasia123'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', 'RATE_LIMITED')
            .having((error) => error.retryAfterSeconds, 'retryAfterSeconds', '30'),
      ),
    );
  });

  test('logout tetap membersihkan sesi walau server menolak', () async {
    final repository = build(
      (_) async => errorBody(500, code: 'INTERNAL_ERROR', message: 'Server bermasalah'),
    );

    // Tidak melempar: pencabutan token yang gagal bukan alasan menahan pengguna di aplikasi.
    await repository.logout();
  });

  test('getWallet membaca saldo + aturan top up dari server', () async {
    final repository = build(
      (_) async => envelopeBody({
        'driver_id': 'drv_1',
        'balance': 45000,
        'currency': 'IDR',
        'topup': {'available': true, 'min_amount': 10000, 'max_amount': 1000000},
      }),
    );

    final wallet = await repository.getWallet();

    expect(adapter.lastRequest.path, '/api/v1/driver/wallet');
    expect(adapter.lastRequest.method, 'GET');
    expect(wallet.balance, 45000);
    expect(wallet.topUpAvailable, isTrue);
    expect(wallet.minTopUpAmount, 10000);
    expect(wallet.maxTopUpAmount, 1000000);
  });

  test('listWalletLedger mengirim limit + kursor dan membaca halamannya', () async {
    final repository = build(
      (_) async => jsonBody(200, {
        'data': [
          {
            'id': 'led_1',
            'delta': -2000,
            'reason': 'platform_fee',
            'ref_order_id': 'ord_1',
            'balance_after': 45000,
            'created_at': '2026-09-30T06:10:00.000Z',
          },
        ],
        'meta': {'has_more': true, 'next_cursor': 'cursor_2'},
      }),
    );

    final page = await repository.listWalletLedger(cursor: 'cursor_1', limit: 20);

    expect(adapter.lastRequest.path, '/api/v1/driver/wallet/ledger');
    expect(adapter.lastRequest.queryParameters, {'cursor': 'cursor_1', 'limit': 20});
    expect(page.items.single.reason, 'platform_fee');
    expect(page.items.single.delta, -2000);
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, 'cursor_2');
  });

  test('listTopUps mengirim limit + kursor dan membaca halaman riwayatnya', () async {
    final repository = build(
      (_) async => jsonBody(200, {
        'data': [
          {
            'id': '2f1c9a54-0000-4000-8000-000000000001',
            'amount': 20000,
            'status': 'paid',
            'provider': 'midtrans',
            'payment_url': null,
            'expires_at': null,
            'paid_at': '2026-10-01T06:05:00.000Z',
            'created_at': '2026-10-01T06:00:00.000Z',
          },
        ],
        'meta': {'has_more': true, 'next_cursor': 'cursor_2'},
      }),
    );

    final page = await repository.listTopUps(cursor: 'cursor_1', limit: 20);

    expect(adapter.lastRequest.path, '/api/v1/driver/wallet/topups');
    expect(adapter.lastRequest.queryParameters, {'cursor': 'cursor_1', 'limit': 20});
    expect(page.items.single.amount, 20000);
    expect(page.items.single.status, DriverTopUpStatus.paid);
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, 'cursor_2');
  });

  test('createTopUp mengirim nominal sebagai angka dan membaca niatnya', () async {
    final repository = build(
      (_) async => envelopeBody({
        'id': '2f1c9a54-0000-4000-8000-000000000001',
        'amount': 50000,
        'status': 'pending',
        'provider': 'midtrans',
        'payment_url': 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
        'expires_at': '2026-09-30T07:00:00.000Z',
        'paid_at': null,
        'created_at': '2026-09-30T06:00:00.000Z',
      }),
    );

    final intent = await repository.createTopUp(50000);

    expect(adapter.lastRequest.path, '/api/v1/driver/wallet/topup');
    expect(adapter.lastRequest.method, 'POST');
    expect(adapter.lastRequest.data, {'amount': 50000});
    expect(intent.status, DriverTopUpStatus.pending);
    expect(intent.hasPaymentPage, isTrue);
  });

  test('getTopUp membaca status satu niat', () async {
    final repository = build(
      (_) async => envelopeBody({
        'id': '2f1c9a54-0000-4000-8000-000000000001',
        'amount': 50000,
        'status': 'paid',
        'provider': 'midtrans',
        'payment_url': null,
        'expires_at': null,
        'paid_at': '2026-09-30T06:05:00.000Z',
        'created_at': '2026-09-30T06:00:00.000Z',
      }),
    );

    final intent = await repository.getTopUp('2f1c9a54-0000-4000-8000-000000000001');

    expect(
      adapter.lastRequest.path,
      '/api/v1/driver/wallet/topup/2f1c9a54-0000-4000-8000-000000000001',
    );
    expect(intent.status, DriverTopUpStatus.paid);
    // Sudah lunas: tidak ada lagi halaman yang perlu dibuka.
    expect(intent.hasPaymentPage, isFalse);
  });

  test('getActiveTopUp membaca tagihan yang masih menunggu', () async {
    final repository = build(
      (_) async => envelopeBody({
        'intent': {
          'id': '2f1c9a54-0000-4000-8000-000000000001',
          'amount': 50000,
          'status': 'pending',
          'provider': 'midtrans',
          'payment_url': 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
          'expires_at': '2026-09-30T07:00:00.000Z',
          'paid_at': null,
          'created_at': '2026-09-30T06:00:00.000Z',
        },
      }),
    );

    final intent = await repository.getActiveTopUp();

    expect(adapter.lastRequest.path, '/api/v1/driver/wallet/topup/active');
    expect(adapter.lastRequest.method, 'GET');
    expect(intent?.status, DriverTopUpStatus.pending);
    expect(intent?.hasPaymentPage, isTrue);
  });

  test('getActiveTopUp tanpa tagihan berjalan mengembalikan null', () async {
    final repository = build((_) async => envelopeBody({'intent': null}));

    expect(await repository.getActiveTopUp(), isNull);
  });

  test('top up yang gateway-nya belum siap tampil sebagai ApiException berkode', () async {
    final repository = build(
      (_) async => errorBody(
        503,
        code: 'PAYMENT_GATEWAY_UNAVAILABLE',
        message: 'Top up belum bisa diproses karena gateway pembayaran belum dikonfigurasi.',
      ),
    );

    await expectLater(
      repository.createTopUp(50000),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', 'PAYMENT_GATEWAY_UNAVAILABLE')
            .having((error) => error.statusCode, 'statusCode', 503),
      ),
    );
  });

  test('register mengirim data pendaftaran dan membaca sesi pending', () async {
    final repository = build(
      (_) async => jsonBody(201, {
        'data': {
          'driver': {'id': 'drv_9', 'name': 'Budi', 'status': 'pending'},
          'access_token': 'access',
          'refresh_token': 'refresh',
          'expires_in': 900,
        },
        'meta': {'request_id': 'req_1'},
      }),
    );

    final session = await repository.register(
      name: ' Budi ',
      phone: ' 081234567890 ',
      password: 'rahasia123',
      plateNumber: 'd 1234 abc',
    );

    expect(adapter.lastRequest.path, '/api/v1/driver/auth/register');
    expect(adapter.lastRequest.method, 'POST');
    expect(adapter.lastRequest.data, {
      'name': 'Budi',
      'phone': '081234567890',
      'password': 'rahasia123',
      // Tanpa pilihan eksplisit, kendaraan bawaan motor; plat dikirim apa adanya dan
      // server yang menormalkannya.
      'vehicle_type': 'motor',
      'plate_number': 'd 1234 abc',
    });
    expect(session.driver.status, DriverAccountStatus.pending);
    expect(session.accessToken, 'access');
  });

  test('register meneruskan jenis kendaraan mobil bila dipilih', () async {
    final repository = build(
      (_) async => jsonBody(201, {
        'data': {
          'driver': {'id': 'drv_10', 'name': 'Sari', 'status': 'pending'},
          'access_token': 'access',
          'refresh_token': 'refresh',
          'expires_in': 900,
        },
        'meta': {'request_id': 'req_2'},
      }),
    );

    await repository.register(
      name: 'Sari',
      phone: '081234567891',
      password: 'rahasia123',
      plateNumber: 'D 5678 DEF',
      vehicleType: 'car',
    );

    expect(adapter.lastRequest.data['vehicle_type'], 'car');
  });

  test('register meneruskan PHONE_TAKEN sebagai ApiException berkode', () async {
    final repository = build(
      (_) async => errorBody(
        409,
        code: 'PHONE_TAKEN',
        message: 'Nomor telepon ini sudah terdaftar.',
      ),
    );

    await expectLater(
      repository.register(
        name: 'Budi',
        phone: '081234567890',
        password: 'rahasia123',
        plateNumber: 'D 1234 ABC',
      ),
      throwsA(
        isA<ApiException>().having((error) => error.code, 'code', 'PHONE_TAKEN'),
      ),
    );
  });

  // Foto profil tidak diuji di sini sebagai jalur tulis karena memang tidak ada: yang
  // memutuskan fotonya adalah admin lewat dashboard, dan aplikasi hanya membacanya dari
  // `photo_url` di `me()`. Menambahkan uji unggah berarti menambahkan jalur yang seharusnya
  // tidak dimiliki aplikasi ini.

  test('foto profil yang dipasang admin terbaca dari me()', () async {
    final repository = build(
      (_) async => envelopeBody({
        'id': 'drv_1',
        'name': 'Budi',
        'photo_url': '/api/v1/driver/me/photo?v=abc.webp',
      }),
    );

    final detail = await repository.me();

    expect(adapter.lastRequest.path, '/api/v1/driver/me');
    expect(detail.profile.photoUrl, '/api/v1/driver/me/photo?v=abc.webp');
  });

  test('uploadDocument mengirim multipart ke jalur jenis dokumennya', () async {
    final repository = build(
      (_) async => envelopeBody({
        'id': 'drv_1',
        'name': 'Budi',
        'documents': [
          {
            'id': 'doc_1',
            'kind': 'ktp',
            'file_url': '/api/v1/driver/me/documents/ktp/file',
          },
        ],
      }),
    );

    final detail = await repository.uploadDocument(
      kind: 'ktp',
      bytes: [9, 8, 7],
      filename: 'ktp.jpg',
      contentType: 'image/jpeg',
    );

    expect(adapter.lastRequest.path, '/api/v1/driver/me/documents/ktp');
    expect(adapter.lastRequest.method, 'POST');
    expect(adapter.lastRequest.data, isA<FormData>());
    expect(detail.documents.single.label, 'KTP');
    // Belum diverifikasi: unggahan baru selalu mereset statusnya di server.
    expect(detail.documents.single.verified, isFalse);
  });

  test('registerDevice mengirim token + platform ke /driver/devices', () async {
    final repository = build((_) async => envelopeBody({'registered': true}));

    await repository.registerDevice(token: 'install_abc', platform: 'android');

    expect(adapter.lastRequest.path, '/api/v1/driver/devices');
    expect(adapter.lastRequest.method, 'POST');
    expect(adapter.lastRequest.data, {'token': 'install_abc', 'platform': 'android'});
  });

  test('forgetDevice memakai DELETE dan menaruh token di body, bukan query', () async {
    final repository = build((_) async => envelopeBody({'removed': true}));

    await repository.forgetDevice(token: 'install_abc');

    expect(adapter.lastRequest.path, '/api/v1/driver/devices');
    expect(adapter.lastRequest.method, 'DELETE');
    expect(adapter.lastRequest.data, {'token': 'install_abc'});
    expect(adapter.lastRequest.queryParameters.containsKey('token'), isFalse);
  });
}
