// Smoke test aplikasi Connect.
//
// Dua kondisi yang dijaga:
// 1. Tanpa sesi → aplikasi mendarat di layar login (bukan beranda kosong).
// 2. Dengan sesi → beranda menampilkan layanan yang benar-benar dilayani backend.
//
// Repository di-override supaya test tidak menyentuh jaringan atau plugin platform.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect/app/app.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/features/auth/data/auth_controller.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.profile});

  final ApiCustomerProfile? profile;

  @override
  Future<ApiAuthSession> login({required String email, required String password}) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiCustomerProfile> me() async {
    if (profile == null) throw UnimplementedError();
    return profile!;
  }

  @override
  Future<ApiCustomerProfile> updateProfile({required String name, required String phone}) async {
    throw UnimplementedError();
  }

  @override
  Future<void> registerDevice({required String token, required String platform}) async {}

  @override
  Future<void> forgetDevice({required String token}) async {}

  @override
  Future<void> logout() async {}
}

const _profile = ApiCustomerProfile(
  id: '11111111-1111-4111-8111-111111111111',
  name: 'Ayu Lestari',
  email: 'ayu@example.com',
  phone: '081234567801',
  status: 'active',
  balance: 90000,
);

void main() {
  // Beranda membaca alamat tersimpan dari SharedPreferences; di uji isinya dikosongkan supaya
  // penyimpanan perangkat tidak pernah dibutuhkan (dan spinner-nya tidak menggantung).
  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  testWidgets('tanpa sesi aplikasi mendarat di layar login', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        tokenStoreProvider.overrideWithValue(TokenStore(const FlutterSecureStorage())),
      ],
    );
    addTearDown(container.dispose);

    // Tidak ada token di storage → controller memutuskan sesi kosong.
    await container.read(authControllerProvider.notifier).restore();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ConnectApp()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Masuk ke Connect'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('dengan sesi beranda menampilkan nama penumpang dan layanan', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository(profile: _profile)),
        tokenStoreProvider.overrideWithValue(
          TokenStore(
            const FlutterSecureStorage(),
            accessToken: 'test-access',
            refreshToken: 'test-refresh',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).restore();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ConnectApp()),
    );
    await tester.pumpAndSettle();

    // Header memakai nama penumpang dari profil (teks kaya — nama tebal).
    expect(
      find.textContaining('Ayu Lestari', findRichText: true),
      findsOneWidget,
    );

    // Kedua layanan kini bisa dipesan: motor dan mobil. Label mengikuti grid
    // lingkaran §6.1 (teks pendek, tanpa deskripsi di bawahnya).
    expect(find.text('Motor'), findsOneWidget);
    expect(find.text('Mobil'), findsOneWidget);
    expect(find.text('Motor, tarif lebih lega'), findsNothing);
    expect(find.text('Sampai 4 orang'), findsNothing);
    // Tidak ada lagi badge "segera" karena mobil sudah tersedia.
    expect(find.text('SEGERA'), findsNothing);
    // Kartu Ojek sudah dihapus dari beranda.
    expect(find.text('Ojek'), findsNothing);

    // Navigasi bawah tetap ada.
    expect(find.text('Beranda'), findsOneWidget);
    expect(find.byIcon(Icons.two_wheeler), findsWidgets);
  });
}
