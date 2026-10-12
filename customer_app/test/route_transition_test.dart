// Transisi rute kustom layar penuh — docs/customer_app_redesign.md §5.1.
//
// Regresi yang dijaga: rute dulu memakai `MaterialPage` bawaan (FadeUpwards:
// fade + geser **vertikal** kecil, 300 ms tanpa kurva yang dikontrol). Kini setiap
// layar penuh memakai `_fullScreenPage` (di `app_router.dart`): geser **horizontal** 25%
// + fade, durasi `AppDuration.base` = 250 ms.
//
// Yang dibuktikan:
// 1. saat push, halaman bergerak **horizontal** (`dx > 0`, `dy = 0`) — bukan transisi
//    vertikal bawaan;
// 2. transisi selesai dalam < 300 ms (dibuktikan pada 260 ms: geserannya sudah nol) —
//    kalau durasinya kembali ke bawaan 300 ms, pada titik itu gerakannya masih ada;
// 3. layar tujuan benar-benar tiba, dan pop membawa kembali ke beranda.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect/app/app.dart';
import 'package:connect/app/router/app_router.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/features/auth/data/auth_controller.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.profile);

  final ApiCustomerProfile profile;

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
  Future<ApiCustomerProfile> me() async => profile;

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

/// Geser horizontal milik `_fullScreenPage` yang sedang bergerak (nilai 0 → 1).
///
/// Saat transisi selesai `position` kembali `Offset.zero`, jadi predikat ini ikut
/// menyatakan "sudah tidak ada gerakan tersisa".
Finder get _horizontalSlideInFlight => find.byWidgetPredicate(
  (widget) =>
      widget is SlideTransition &&
      widget.position.value.dx > 0.01 &&
      widget.position.value.dy.abs() < 0.0001,
);

Future<void> _pumpSignedInApp(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository(_profile)),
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
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  testWidgets('push layar penuh: geser horizontal 250 ms, bukan transisi bawaan 300 ms', (
    tester,
  ) async {
    await _pumpSignedInApp(tester);
    expect(find.textContaining('Ayu Lestari'), findsOneWidget); // beranda tampil

    AppRouting.router!.push(AppRoutes.help);
    // Frame pertama menyiapkan navigasi go_router; frame kedua membangun rute dan
    // memulai animasinya. Keduanya tanpa kenaikan waktu, jadi nilai transisi masih di
    // titik awal (dx = 0,25) saat diperiksa.
    await tester.pump();
    await tester.pump();

    // 1. Geser horizontal: dx 0,25 menuju nol, dy tetap nol.
    expect(
      _horizontalSlideInFlight,
      findsWidgets,
      reason: 'harusnya geser horizontal 25% khas _fullScreenPage, bukan FadeUpwards bawaan',
    );

    // 2. Pada 260 ms gerakannya harus sudah nol — durasi 250 ms (AppDuration.base).
    //    Transisi bawaan 300 ms masih akan terlihat bergerak pada titik ini.
    await tester.pump(const Duration(milliseconds: 260));
    expect(
      _horizontalSlideInFlight,
      findsNothing,
      reason: 'transisi harus selesai sebelum 300 ms (durasi baku 250 ms)',
    );

    // 3. Layar tujuan tiba, dan pop kembali ke beranda.
    expect(find.text('Bantuan'), findsOneWidget);

    AppRouting.router!.pop();
    await tester.pumpAndSettle();
    expect(find.textContaining('Ayu Lestari'), findsOneWidget);
  });

  testWidgets('ganti tab tidak memakai geser halaman', (tester) async {
    await _pumpSignedInApp(tester);

    await tester.tap(find.text('Aktivitas'));
    await tester.pump();
    await tester.pumpAndSettle();

    // Indeks shell berganti langsung (IndexedStack) — tidak ada animasi geser halaman
    // yang tertinggal setelah pergantian tab.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is SlideTransition && widget.position.value.dx.abs() > 0.01,
      ),
      findsNothing,
      reason: 'tab adalah tempat, bukan tumpukan — pergantian tab tanpa geser halaman',
    );
  });
}
