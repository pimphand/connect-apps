import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/token_store.dart';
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
  AuthController(this._repository, this._tokens) : super(const AuthRestoring());

  final AuthRepository _repository;
  final TokenStore _tokens;

  /// Dipanggil sekali saat app dibuka: token di storage dipakai untuk mengambil profil.
  Future<void> restore() async {
    if (!_tokens.hasToken) {
      state = const AuthSignedOut();
      return;
    }

    state = const AuthRestoring();

    try {
      state = AuthSignedIn(await _repository.me());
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
  }

  Future<void> refreshProfile() async {
    if (state is! AuthSignedIn) return;

    try {
      state = AuthSignedIn(await _repository.me());
    } on ApiException {
      // Profil gagal dimuat ulang bukan alasan mengeluarkan pengguna.
    }
  }

  Future<void> signOut() async {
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
  return AuthController(ref.watch(authRepositoryProvider), ref.watch(tokenStoreProvider));
});

/// Profil penumpang yang sedang masuk (`null` kalau belum).
final currentUserProvider = Provider<ApiCustomerProfile?>((ref) {
  final state = ref.watch(authControllerProvider);
  return state is AuthSignedIn ? state.user : null;
});
