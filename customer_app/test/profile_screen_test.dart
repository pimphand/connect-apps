// Layar Profil: isian divalidasi dengan aturan yang sama seperti server, dan perubahan baru
// diterapkan setelah server menerimanya — supaya yang tampil tidak pernah berbeda dari yang
// benar-benar tersimpan.

import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/features/auth/data/auth_controller.dart';
import 'package:connect/features/profile/presentation/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _profile = ApiCustomerProfile(
  id: '11111111-1111-4111-8111-111111111111',
  name: 'Ayu Lestari',
  email: 'ayu@example.com',
  phone: '081234567801',
  status: 'active',
  balance: 90000,
);

class _FakeAuthRepository implements AuthRepository {
  ({String name, String phone})? updated;

  @override
  Future<ApiAuthSession> login({required String email, required String password}) {
    throw UnimplementedError();
  }

  @override
  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<ApiCustomerProfile> me() async => _profile;

  @override
  Future<ApiCustomerProfile> updateProfile({required String name, required String phone}) async {
    updated = (name: name, phone: phone);
    return _profile.copyWith(name: name, phone: phone);
  }

  @override
  Future<void> registerDevice({required String token, required String platform}) async {}

  @override
  Future<void> forgetDevice({required String token}) async {}

  @override
  Future<void> logout() async {}
}

Future<void> _pumpProfile(WidgetTester tester, _FakeAuthRepository repository) async {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      // Layar ini hanya butuh profil yang sudah masuk; tidak perlu memulihkan sesi nyata.
      currentUserProvider.overrideWithValue(_profile),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: ProfileScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapSimpan(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Simpan'));
  await tester.tap(find.text('Simpan'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('menyimpan nama & telepon mengirim keduanya ke server', (tester) async {
    final repository = _FakeAuthRepository();
    await _pumpProfile(tester, repository);

    await tester.enterText(find.byType(TextField).at(0), 'Ayu Pertiwi');
    await tester.enterText(find.byType(TextField).at(1), '081234567899');
    await _tapSimpan(tester);

    expect(repository.updated, (name: 'Ayu Pertiwi', phone: '081234567899'));
    expect(find.text('Profil tersimpan'), findsOneWidget);
  });

  testWidgets('nomor telepon tidak valid ditolak sebelum ke server', (tester) async {
    final repository = _FakeAuthRepository();
    await _pumpProfile(tester, repository);

    await tester.enterText(find.byType(TextField).at(1), '12345');
    await _tapSimpan(tester);

    expect(repository.updated, isNull);
    expect(find.text('Nomor telepon Indonesia tidak valid.'), findsOneWidget);
  });
}
