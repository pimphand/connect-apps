import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_exception.dart';
import '../repositories/auth_repository.dart';
import 'device_token_source.dart';

/// Mendaftarkan dan melupakan perangkat penumpang untuk notifikasi push.
///
/// **Tidak pernah melempar.** Notifikasi adalah pelengkap: gagal mendaftar tidak boleh
/// menggagalkan login, dan gagal melupakan tidak boleh menahan pengguna di aplikasi.
///
/// Memakai jalur produksi yang sama dengan sisa aplikasi (repository + token sesi), sehingga
/// yang diuji di lapisan ini adalah perilaku rilis, bukan jalur alternatif.
class DeviceRegistrar {
  DeviceRegistrar(this._repository, this._tokenSource);

  final AuthRepository _repository;
  final DeviceTokenSource _tokenSource;

  StreamSubscription<void>? _refreshSubscription;

  /// Mendaftarkan perangkat sekarang, lalu mulai menyimak rotasi token.
  ///
  /// Rotasi disimak karena token FCM bisa berubah kapan saja (aplikasi dipulihkan dari
  /// cadangan, cache dibersihkan). Tanpa ini, penumpang yang lama tidak keluar-masuk akan
  /// diam-diam berhenti menerima kabar saldo — tanpa galat apa pun yang terlihat.
  Future<void> register() async {
    await _send();
    _refreshSubscription ??= _tokenSource.tokenRefresh.listen((_) => unawaited(_send()));
  }

  /// Melupakan perangkat dan berhenti menyimak rotasi.
  ///
  /// Dipanggil **sebelum** token sesi dicabut: sesudah `logout()` permintaan ini akan ditolak,
  /// dan ponselnya tetap menerima notifikasi saldo milik penumpang ini.
  Future<void> forget() async {
    await _refreshSubscription?.cancel();
    _refreshSubscription = null;

    try {
      final token = await _tokenSource.token();
      if (token == null) return;

      await _repository.forgetDevice(token: token);
    } on ApiException {
      // Diabaikan dengan sengaja.
    } on Exception {
      // Diabaikan dengan sengaja.
    }
  }

  Future<void> _send() async {
    try {
      final token = await _tokenSource.token();
      if (token == null) return;

      await _repository.registerDevice(token: token, platform: _tokenSource.platform);
    } on ApiException {
      // Sesi mungkin belum siap di server; dicoba lagi pada aksi berikutnya.
    } on Exception {
      // Jaringan perangkat: token tetap diperoleh lokal dan dikirim pada kesempatan berikutnya.
    }
  }
}

final deviceRegistrarProvider = Provider<DeviceRegistrar>((ref) {
  return DeviceRegistrar(
    ref.watch(authRepositoryProvider),
    ref.watch(deviceTokenSourceProvider),
  );
});
