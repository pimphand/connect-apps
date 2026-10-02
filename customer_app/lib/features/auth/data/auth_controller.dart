import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/token_store.dart';
import '../../../core/notifications/device_registrar.dart';
import '../../../core/repositories/auth_repository.dart';

/// Status sesi penumpang.
sealed class AuthState {
  const AuthState();
}

/// Sesi sedang dipulihkan dari secure storage (tampilkan splash, jangan layar login).
final class AuthRestoring extends AuthState {
  const AuthRestoring();
}

final class AuthSignedOut extends AuthState {
  const AuthSignedOut({this.message});

  /// Terisi kalau pengguna keluar karena sesi ditolak server, bukan karena keluar sendiri.
  final String? message;
}

final class AuthSignedIn extends AuthState {
  const AuthSignedIn(this.user);

  final ApiCustomerProfile user;
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._repository, this._tokens, this._devices)
      : super(const AuthRestoring());

  final AuthRepository _repository;
  final TokenStore _tokens;

  /// Mendaftarkan perangkat untuk notifikasi push setelah sesi terbentuk.
  ///
  /// Pendaftaran hanya dilakukan di momen "sesi baru terbentuk" (masuk/daftar/memulihkan
  /// sesi), **bukan** setiap aplikasi dibuka berkali-kali: token tidak berubah-ubah, dan
  /// pembaruan token datang sebagai event dari FCM — bukan dari pembacaan berkala (§5.3).
  final DeviceRegistrar _devices;

  /// Dipanggil sekali saat app dibuka: token di storage dipakai untuk mengambil profil.
  Future<void> restore() async {
    if (!_tokens.hasToken) {
      state = const AuthSignedOut();
      return;
    }

    state = const AuthRestoring();

    try {
      state = AuthSignedIn(await _repository.me());

      // Perangkat didaftarkan juga di sini, bukan hanya saat masuk/daftar. Tanpa ini, penumpang
      // yang sudah masuk sebelum fitur notifikasi ada — atau yang sesinya pulih dari storage
      // setiap kali aplikasi dibuka tanpa pernah menekan Masuk lagi — tidak pernah mendaftarkan
      // tokennya, dan gejalanya persis "notifikasi tidak muncul" tanpa galat di mana pun.
      await _devices.register();
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        await _tokens.clear();
        state = const AuthSignedOut(message: 'Sesi berakhir, silakan masuk kembali');
      } else {
        // Server/ jaringan bermasalah: token masih ada, tapi profil belum bisa dipastikan.
        state = AuthSignedOut(message: error.message);
      }
    }
  }

  /// Melempar [ApiException] supaya layar login bisa menampilkan pesannya.
  Future<void> signIn({required String email, required String password}) async {
    final session = await _repository.login(email: email, password: password);
    await _persist(session);
    await _devices.register();
  }

  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    final session = await _repository.register(
      name: name,
      email: email,
      phone: phone,
      password: password,
    );
    await _persist(session);
    await _devices.register();
  }

  Future<void> refreshProfile() async {
    if (state is! AuthSignedIn) return;

    try {
      state = AuthSignedIn(await _repository.me());
    } on ApiException {
      // Profil gagal dimuat ulang bukan alasan mengeluarkan pengguna.
    }
  }

  /// Menyimpan nama & telepon ke server lalu memperbarui profil yang dipakai seluruh layar.
  ///
  /// Melempar [ApiException] (mis. `PHONE_TAKEN`) supaya layar Profil bisa menampilkan pesannya;
  /// perubahan baru diterapkan ke state **setelah** server menerimanya.
  Future<void> updateProfile({required String name, required String phone}) async {
    state = AuthSignedIn(await _repository.updateProfile(name: name, phone: phone));
  }

  Future<void> signOut() async {
    // Perangkat dilupakan **sebelum** token sesi dicabut: sesudah `logout()` permintaan ini
    // akan ditolak, dan ponselnya tetap menerima notifikasi saldo milik penumpang ini.
    await _devices.forget();
    await _repository.logout();
    await _tokens.clear();
    state = const AuthSignedOut();
  }

  Future<void> _persist(ApiAuthSession session) async {
    // Token lama dihapus **sebelum** yang baru disimpan: sesi sebelumnya tidak boleh
    // tertinggal di storage (server juga sudah mencabut refresh token lamanya saat login).
    await _tokens.clear();

    await _tokens.save(
      TokenPair(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        expiresAt: DateTime.now().add(Duration(seconds: session.expiresIn)),
      ),
    );

    state = AuthSignedIn(session.user);
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(
    ref.watch(authRepositoryProvider),
    ref.watch(tokenStoreProvider),
    ref.watch(deviceRegistrarProvider),
  );
});

/// Profil penumpang yang sedang masuk (`null` kalau belum).
final currentUserProvider = Provider<ApiCustomerProfile?>((ref) {
  final state = ref.watch(authControllerProvider);
  return state is AuthSignedIn ? state.user : null;
});
