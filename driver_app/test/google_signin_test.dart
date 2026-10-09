// Masuk dengan Google diuji sampai ke lapisan yang paling mudah salah tanpa terlihat:
// kontrak HTTP-nya, formulir kelanjutan saat akun Google belum terdaftar, dan tombolnya di
// layar masuk. Tidak ada SDK Google maupun jaringan yang disentuh — layar memakai layanan
// tiruan, repository memakai adapter Dio tiruan.

import 'package:connect_driver/app/router/app_router.dart';
import 'package:connect_driver/core/auth/google_sign_in_service.dart';
import 'package:connect_driver/core/device/device_info_service.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:connect_driver/core/network/api_client.dart';
import 'package:connect_driver/core/network/api_exception.dart';
import 'package:connect_driver/core/network/token_store.dart';
import 'package:connect_driver/core/notifications/device_registrar.dart';
import 'package:connect_driver/core/notifications/device_token_source.dart';
import 'package:connect_driver/core/repositories/driver_repository.dart';
import 'package:connect_driver/features/auth/data/auth_controller.dart';
import 'package:connect_driver/features/auth/presentation/login_screen.dart';
import 'package:connect_driver/features/auth/presentation/register_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fake_api.dart';

/// Sumber token perangkat yang tidak punya token: `DeviceRegistrar` lalu tidak mengirim
/// apa pun (Firebase memang tidak ada di `flutter test`).
class _NoDeviceToken implements DeviceTokenSource {
  @override
  Future<String?> token() async => null;

  @override
  String get platform => 'android';

  @override
  Stream<void> get tokenRefresh => const Stream<void>.empty();
}

class _FakeGoogleSignIn implements GoogleSignInService {
  _FakeGoogleSignIn({this.result, this.error});

  GoogleSignInResult? result;
  Object? error;

  @override
  Future<GoogleSignInResult> signIn() async {
    final failure = error;
    if (failure != null) throw failure;
    return result!;
  }
}

/// Repository tiruan: hanya jalur auth yang diuji yang diimplementasikan; sisanya dilempar
/// lewat `noSuchMethod` supaya uji gagal keras kalau layar tiba-tiba memanggil endpoint lain.
class _FakeAuthRepository implements DriverRepository {
  /// Panggilan `googleSignIn` yang terekam, untuk memeriksa isinya satu per satu.
  final List<Map<String, dynamic>> googleCalls = [];

  /// Galat yang dilemparkan pada panggilan `googleSignIn` berikutnya.
  Object? googleError;

  DriverProfile get _profile => const DriverProfile(
    id: 'drv_1',
    name: 'Budi Santoso',
    phone: '081298765401',
    vehicleType: 'motor',
    plateNumber: 'D1234ABC',
    status: DriverAccountStatus.pending,
    isOnline: false,
  );

  DriverAuthSession get _session => DriverAuthSession(
    driver: _profile,
    accessToken: 'access-google',
    refreshToken: 'refresh-google',
    expiresIn: 900,
  );

  @override
  Future<DriverAuthSession> googleSignIn({
    required String idToken,
    String? name,
    String? phone,
    String? plateNumber,
    String? vehicleType,
  }) async {
    googleCalls.add({
      'id_token': idToken,
      'name': name,
      'phone': phone,
      'plate_number': plateNumber,
      'vehicle_type': vehicleType,
    });

    final failure = googleError;
    if (failure != null) throw failure;

    return _session;
  }

  @override
  Future<DriverDetail> me() async =>
      DriverDetail(profile: _profile, documents: const [], completedOrders: 0, cancelledOrders: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    '${invocation.memberName} tidak dipakai di uji ini',
  );
}

ProviderContainer _container({
  required DriverRepository repository,
  GoogleSignInService? google,
  bool showGoogleLogin = false,
}) {
  final container = ProviderContainer(
    overrides: [
      driverRepositoryProvider.overrideWithValue(repository),
      // Tombol Google tersembunyi secara bawaan (lihat `googleLoginVisibleProvider`);
      // uji alur yang butuh tombolnya menyalakan override ini — uji tersembunyi tidak.
      if (showGoogleLogin) googleLoginVisibleProvider.overrideWithValue(true),
      // `persist: false` → token hanya di memori; secure storage adalah plugin platform
      // yang tidak ada di `flutter test` (lihat catatan di TokenStore).
      tokenStoreProvider.overrideWithValue(
        TokenStore(const FlutterSecureStorage(), persist: false),
      ),
      deviceRegistrarProvider.overrideWithValue(
        DeviceRegistrar(repository, _NoDeviceToken()),
      ),
      if (google != null) googleSignInServiceProvider.overrideWithValue(google),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('kontrak HTTP', () {
    late FakeHttpClientAdapter adapter;

    HttpDriverRepository build(Future<ResponseBody> Function(RequestOptions options) responder) {
      adapter = FakeHttpClientAdapter(responder);

      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = adapter;

      return HttpDriverRepository(
        ApiClient(
          dio,
          tokenStore: TokenStore(
            const FlutterSecureStorage(),
            accessToken: 'token-abc',
            persist: false,
          ),
        ),
        DeviceInfoService(),
      );
    }

    test('masuk ke akun yang sudah ada hanya mengirim id_token + device', () async {
      final repository = build(
        (_) async => envelopeBody({
          'driver': {'id': 'drv_1', 'name': 'Budi', 'status': 'pending'},
          'access_token': 'access',
          'refresh_token': 'refresh',
          'expires_in': 900,
        }),
      );

      await repository.googleSignIn(idToken: 'token-google-panjang-sekali');

      expect(adapter.lastRequest.path, '/api/v1/driver/auth/google');
      expect(adapter.lastRequest.method, 'POST');
      // Tidak ada satu pun field pendaftaran — server yang menentukan apakah akunnya ada.
      expect(adapter.lastRequest.data, {
        'id_token': 'token-google-panjang-sekali',
        // Plugin perangkat tidak tersedia di `flutter test`, jadi mapnya kosong (bukan hilang).
        'device': <String, dynamic>{},
      });
    });

    test('pendaftaran pertama mengirim data kendaraan lengkap', () async {
      final repository = build(
        (_) async => envelopeBody({
          'driver': {'id': 'drv_2', 'name': 'Budi', 'status': 'pending'},
          'access_token': 'access',
          'refresh_token': 'refresh',
          'expires_in': 900,
        }),
      );

      await repository.googleSignIn(
        idToken: 'token-google-panjang-sekali',
        name: ' Budi Santoso ',
        phone: ' 081298765401 ',
        plateNumber: ' D 1234 ABC ',
        vehicleType: 'car',
      );

      expect(adapter.lastRequest.data, {
        'id_token': 'token-google-panjang-sekali',
        'device': <String, dynamic>{},
        'name': 'Budi Santoso',
        'phone': '081298765401',
        'vehicle_type': 'car',
        'plate_number': 'D 1234 ABC',
      });
    });

    test('GOOGLE_PROFILE_REQUIRED diteruskan sebagai ApiException dengan kode itu', () async {
      final repository = build(
        (_) async => errorBody(
          409,
          code: 'GOOGLE_PROFILE_REQUIRED',
          message: 'Lengkapi data kendaraan untuk menyelesaikan pendaftaran.',
        ),
      );

      await expectLater(
        repository.googleSignIn(idToken: 'token-google-panjang-sekali'),
        throwsA(
          isA<ApiException>()
              .having((error) => error.code, 'code', 'GOOGLE_PROFILE_REQUIRED')
              .having((error) => error.statusCode, 'statusCode', 409),
        ),
      );
    });
  });

  group('formulir kelanjutan (mode Google)', () {
    Future<void> pumpRegister(
      WidgetTester tester,
      ProviderContainer container, {
      GoogleSignInResult? google,
    }) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: RegisterScreen(
              google: google ??
                  const GoogleSignInResult(
                    idToken: 'token-google-panjang-sekali',
                    name: 'Budi Santoso',
                    email: 'budi.santoso@gmail.com',
                  ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('nama terisi dari Google, email tampil, dan kolom sandi tidak ada', (
      tester,
    ) async {
      await pumpRegister(tester, _container(repository: _FakeAuthRepository()));

      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('budi.santoso@gmail.com'), findsOneWidget);

      // Pemiliknya masuk lewat Google: tidak ada kata sandi untuk diketik, apalagi diulang.
      expect(find.text('Kata sandi'), findsNothing);
      expect(find.text('Ulangi kata sandi'), findsNothing);

      // Pendaftaran biasa tetap meminta sandi — dipastikan lewat layar tanpa `google`.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(repository: _FakeAuthRepository()),
          child: const MaterialApp(home: RegisterScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kata sandi'), findsOneWidget);
    });

    testWidgets('mengirim id_token + data kendaraan lalu membuka sesi', (tester) async {
      final repository = _FakeAuthRepository();
      final container = _container(repository: repository);

      await pumpRegister(tester, container);

      // Urutan kolom di mode Google: nama, telepon, jenis kendaraan (chip), nomor polisi.
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(3));

      await tester.enterText(fields.at(1), '081298765401');
      await tester.enterText(fields.at(2), 'D 1234 ABC');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Selesaikan pendaftaran'));
      await tester.pumpAndSettle();

      expect(repository.googleCalls, hasLength(1));
      expect(repository.googleCalls.single, {
        'id_token': 'token-google-panjang-sekali',
        'name': 'Budi Santoso',
        'phone': '081298765401',
        'plate_number': 'D 1234 ABC',
        'vehicle_type': 'motor',
      });

      // Sesi langsung terbentuk — router-lah yang membawa ke layar menunggu verifikasi.
      expect(container.read(authControllerProvider), isA<AuthSignedIn>());
    });

    testWidgets('telepon yang belum diisi menahan pengiriman', (tester) async {
      final repository = _FakeAuthRepository();

      await pumpRegister(tester, _container(repository: repository));

      await tester.tap(find.text('Selesaikan pendaftaran'));
      await tester.pumpAndSettle();

      expect(find.text('Nomor telepon wajib diisi'), findsOneWidget);
      expect(repository.googleCalls, isEmpty);
    });
  });

  group('tombol Google di layar masuk', () {
    /// [showGoogleLogin] bawaan `true` karena kelompok ini menguji alur tombolnya;
    /// nilai `false` berarti tanpa override — provider memakai bawaan aplikasi (mati).
    Future<GoRouter> pumpLogin(
      WidgetTester tester, {
      required _FakeAuthRepository repository,
      required _FakeGoogleSignIn google,
      bool showGoogleLogin = true,
    }) async {
      final router = GoRouter(
        initialLocation: AppRoutes.login,
        routes: [
          GoRoute(path: AppRoutes.login, builder: (context, state) => const LoginScreen()),
          GoRoute(
            path: AppRoutes.registerGoogle,
            builder: (context, state) => RegisterScreen(
              google: state.extra is GoogleSignInResult
                  ? state.extra as GoogleSignInResult
                  : null,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(
            repository: repository,
            google: google,
            showGoogleLogin: showGoogleLogin,
          ),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      return router;
    }

    testWidgets('secara bawaan tombolnya tersembunyi — hanya masuk telepon yang tampil', (
      tester,
    ) async {
      await pumpLogin(
        tester,
        repository: _FakeAuthRepository(),
        google: _FakeGoogleSignIn(),
        showGoogleLogin: false,
      );

      // Pilihan Google (tombol + pemisah "atau") tidak ada — sementara disembunyikan
      // selama kredensial OAuth belum beres (lihat `googleLoginVisibleProvider`).
      expect(find.text('Masuk dengan Google'), findsNothing);
      expect(find.text('atau'), findsNothing);

      // Jalur utama tidak ikut hilang.
      expect(find.text('Masuk'), findsOneWidget);
      expect(find.text('Belum punya akun? Daftar sekarang'), findsOneWidget);
    });

    testWidgets('akun Google yang belum terdaftar dibawa ke formulir kelanjutan', (tester) async {
      final repository = _FakeAuthRepository()
        ..googleError = const ApiException(
          code: 'GOOGLE_PROFILE_REQUIRED',
          statusCode: 409,
          message: 'Lengkapi data kendaraan untuk menyelesaikan pendaftaran.',
        );
      final google = _FakeGoogleSignIn(
        result: const GoogleSignInResult(
          idToken: 'token-google-panjang-sekali',
          name: 'Budi Santoso',
          email: 'budi.santoso@gmail.com',
        ),
      );

      final router = await pumpLogin(tester, repository: repository, google: google);

      await tester.tap(find.text('Masuk dengan Google'));
      await tester.pumpAndSettle();

      expect(router.state.uri.path, AppRoutes.registerGoogle);
      expect(find.text('Lengkapi pendaftaran'), findsWidgets);
      expect(find.text('budi.santoso@gmail.com'), findsOneWidget);
      expect(find.text('Kata sandi'), findsNothing);

      // Token yang sama yang tadi dipakai server — bukan token baru dari sesi kedua.
      expect(repository.googleCalls.single['id_token'], 'token-google-panjang-sekali');
      // Belum ada data kendaraan: server yang memintanya, bukan klien yang menebak.
      expect(repository.googleCalls.single['phone'], isNull);
    });

    testWidgets('membatalkan pilihan akun tidak menampilkan galat apa pun', (tester) async {
      final google = _FakeGoogleSignIn(error: GoogleSignInCanceledException());

      await pumpLogin(tester, repository: _FakeAuthRepository(), google: google);

      await tester.tap(find.text('Masuk dengan Google'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(find.text('Tidak bisa masuk dengan Google. Coba lagi.'), findsNothing);
    });

    testWidgets('galat server tetap tampil di panel yang sama dengan login telepon', (
      tester,
    ) async {
      final repository = _FakeAuthRepository()
        ..googleError = const ApiException(
          code: 'DRIVER_SUSPENDED',
          statusCode: 403,
          message: 'Akun driver ditangguhkan. Hubungi admin Connect.',
        );

      await pumpLogin(
        tester,
        repository: repository,
        google: _FakeGoogleSignIn(
          result: const GoogleSignInResult(idToken: 'token-google-panjang-sekali'),
        ),
      );

      await tester.tap(find.text('Masuk dengan Google'));
      await tester.pumpAndSettle();

      expect(find.text('Akunmu ditangguhkan. Hubungi admin untuk keterangan.'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });
  });
}
