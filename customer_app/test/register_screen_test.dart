// Layar daftar akun: aturan validasi harus sama dengan skema Zod server, dan
// pendaftaran yang berhasil harus langsung membawa pengguna ke beranda.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect/app/app.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/network/api_exception.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/features/auth/data/auth_controller.dart';

const _profile = ApiCustomerProfile(
  id: '33333333-3333-4333-8333-333333333333',
  name: 'Penumpang Baru',
  email: 'baru@example.com',
  phone: '081234567890',
  status: 'active',
  balance: 0,
);

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.registerError});

  final ApiException? registerError;
  int registerCalls = 0;

  /// Data yang benar-benar dikirim app ke server (untuk memeriksa normalisasi).
  Map<String, String>? lastRegistration;

  /// Dipakai untuk memastikan layar masuk tetap bisa ditempati controller.
  ApiCustomerProfile? get _user => registerCalls > 0 ? _profile : null;

  @override
  Future<ApiAuthSession> login({required String email, required String password}) async {
    return ApiAuthSession(
      user: _profile,
      accessToken: 'token',
      refreshToken: 'refresh',
      expiresIn: 900,
    );
  }

  @override
  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    registerCalls++;
    lastRegistration = {'name': name, 'email': email, 'phone': phone, 'password': password};

    final error = registerError;
    if (error != null) throw error;

    return ApiAuthSession(
      user: _profile.copyWith(name: name, email: email, phone: phone),
      accessToken: 'token',
      refreshToken: 'refresh',
      expiresIn: 900,
    );
  }

  @override
  Future<ApiCustomerProfile> me() async {
    final user = _user;
    if (user == null) throw const ApiException(message: 'Belum masuk', statusCode: 401);
    return user;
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

ProviderContainer _container(AuthRepository repository) {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      tokenStoreProvider.overrideWithValue(
        TokenStore(const FlutterSecureStorage(), persist: false),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _pumpRegisterScreen(WidgetTester tester, ProviderContainer container) async {
  // Formulir daftar lebih tinggi dari viewport bawaan test (800x600); pakai layar
  // ponsel yang realistis supaya tombol "Daftar" dan tautan masuk terlihat.
  tester.view.physicalSize = const Size(360, 1500);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await container.read(authControllerProvider.notifier).restore();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ConnectApp()),
  );

  // Router mengarahkan pengguna tanpa sesi ke /login; buka layar daftar dari tautannya.
  await tester.pumpAndSettle();
  await tester.tap(find.text('Belum punya akun? Daftar'));
  await tester.pumpAndSettle();
}


/// Menggulir ke tombol lalu menekannya (formulir bisa lebih tinggi dari layar).
Future<void> _tapSubmit(WidgetTester tester) async {
  final submit = find.text('Daftar');
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

void main() {
  // Beranda membaca alamat tersimpan dari SharedPreferences; di uji isinya dikosongkan.
  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  testWidgets('menolak input yang tidak memenuhi aturan server', (tester) async {
    final repository = _FakeAuthRepository();
    await _pumpRegisterScreen(tester, _container(repository));

    expect(find.text('Buat akun Connect'), findsOneWidget);

    // Semua kosong → setiap field memberi tahu apa yang kurang.
    await _tapSubmit(tester);

    expect(find.text('Nama wajib diisi'), findsOneWidget);
    expect(find.text('Email wajib diisi'), findsOneWidget);
    expect(find.text('Nomor HP wajib diisi'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi'), findsOneWidget);

    // Nama terlalu pendek, nomor bukan nomor Indonesia, sandi < 8 karakter.
    await tester.enterText(find.byType(TextFormField).at(0), 'Al');
    await tester.enterText(find.byType(TextFormField).at(1), 'bukan-email');
    await tester.enterText(find.byType(TextFormField).at(2), '+1 555 0100');
    await tester.enterText(find.byType(TextFormField).at(3), 'pendek');
    await tester.enterText(find.byType(TextFormField).at(4), 'berbeda');

    await _tapSubmit(tester);

    expect(find.text('Nama minimal 3 karakter'), findsOneWidget);
    expect(find.text('Format email tidak valid'), findsOneWidget);
    expect(find.text('Gunakan nomor Indonesia, mis. 081234567890'), findsOneWidget);
    expect(find.text('Kata sandi minimal 8 karakter'), findsOneWidget);

    // Tidak ada permintaan yang boleh dikirim kalau validasi lokal gagal.
    expect(repository.registerCalls, 0);
  });

  testWidgets('mendaftar dengan data valid lalu masuk ke beranda', (tester) async {
    final repository = _FakeAuthRepository();
    await _pumpRegisterScreen(tester, _container(repository));

    await tester.enterText(find.byType(TextFormField).at(0), 'Penumpang Baru');
    await tester.enterText(find.byType(TextFormField).at(1), 'baru@example.com');
    // Nomor diketik dengan spasi & tanda hubung: app harus menormalkannya.
    await tester.enterText(find.byType(TextFormField).at(2), '0812-3456-7890');
    await tester.enterText(find.byType(TextFormField).at(3), 'Rahasia#2026');
    await tester.enterText(find.byType(TextFormField).at(4), 'Rahasia#2026');

    await _tapSubmit(tester);

    expect(repository.registerCalls, 1);
    expect(repository.lastRegistration?['phone'], '081234567890');
    expect(repository.lastRegistration?['email'], 'baru@example.com');

    // Sesi aktif → router membawa ke beranda.
    expect(find.text('Beranda'), findsOneWidget);
    expect(find.textContaining('Penumpang Baru'), findsOneWidget);
  });

  testWidgets('menampilkan pesan server saat email sudah terdaftar', (tester) async {
    final repository = _FakeAuthRepository(
      registerError: const ApiException(
        message: 'Email sudah terdaftar. Gunakan email lain.',
        code: 'EMAIL_TAKEN',
        statusCode: 409,
      ),
    );
    await _pumpRegisterScreen(tester, _container(repository));

    await tester.enterText(find.byType(TextFormField).at(0), 'Penumpang Baru');
    await tester.enterText(find.byType(TextFormField).at(1), 'ayu@example.com');
    await tester.enterText(find.byType(TextFormField).at(2), '081234567890');
    await tester.enterText(find.byType(TextFormField).at(3), 'Rahasia#2026');
    await tester.enterText(find.byType(TextFormField).at(4), 'Rahasia#2026');

    await _tapSubmit(tester);

    expect(find.text('Email sudah terdaftar. Gunakan email lain.'), findsOneWidget);
    // Pesan galat muncul lewat AnimatedSwitcher — fade, bukan tempes (§6 auth).
    expect(
      find.descendant(
        of: find.byType(AnimatedSwitcher),
        matching: find.text('Email sudah terdaftar. Gunakan email lain.'),
      ),
      findsOneWidget,
    );
    // Tetap di layar daftar supaya data bisa diperbaiki.
    expect(find.text('Buat akun Connect'), findsOneWidget);
  });

  testWidgets('menyembunyikan pesan server begitu pengguna memperbaiki isian', (tester) async {
    final repository = _FakeAuthRepository(
      registerError: const ApiException(
        message: 'Email sudah terdaftar. Gunakan email lain.',
        code: 'EMAIL_TAKEN',
        statusCode: 409,
      ),
    );
    await _pumpRegisterScreen(tester, _container(repository));

    await tester.enterText(find.byType(TextFormField).at(0), 'Penumpang Baru');
    await tester.enterText(find.byType(TextFormField).at(1), 'ayu@example.com');
    await tester.enterText(find.byType(TextFormField).at(2), '081234567890');
    await tester.enterText(find.byType(TextFormField).at(3), 'Rahasia#2026');
    await tester.enterText(find.byType(TextFormField).at(4), 'Rahasia#2026');

    await _tapSubmit(tester);
    expect(find.text('Email sudah terdaftar. Gunakan email lain.'), findsOneWidget);

    // Begitu satu kolom diubah, pesan lama tidak lagi relevan dan harus hilang.
    await tester.enterText(find.byType(TextFormField).at(1), 'lain@example.com');
    await tester.pumpAndSettle();
    expect(find.text('Email sudah terdaftar. Gunakan email lain.'), findsNothing);
  });
}
