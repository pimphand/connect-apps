import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../app/config/app_config.dart';

/// Hasil satu kali "Masuk dengan Google": token untuk server plus data yang hanya dipakai
/// untuk mengisi formulir pendaftaran saat akunnya belum ada.
class GoogleSignInResult {
  const GoogleSignInResult({required this.idToken, this.name, this.email});

  /// ID token utuh — dikirim ke server dan **diverifikasi di sana**, tidak pernah dipercaya
  /// oleh aplikasi ini sendiri.
  final String idToken;

  /// Nama & email dari akun Google; dipakai sebagai isi awal formulir "Lengkapi pendaftaran".
  final String? name;
  final String? email;
}

/// Pengguna membatalkan pemilihan akun — bukan kesalahan, jadi tidak ada pesan yang perlu
/// ditampilkan (laporannya memang tidak ada gunanya).
class GoogleSignInCanceledException implements Exception {}

/// Konfigurasi OAuth belum ada di build ini (client ID tidak terisi di mana pun:
/// `--dart-define` maupun berkas native `google-services.json`/`Info.plist`).
class GoogleSignInNotConfiguredException implements Exception {}

/// Galat lain dari SDK Google (jaringan, layanan Google sedang bermasalah, …).
class GoogleSignInFailedException implements Exception {
  GoogleSignInFailedException([this.description]);
  final String? description;
}

/// Satu-satunya pintu aplikasi ke `google_sign_in`.
///
/// Dipisah di balik interface supaya layar tidak menyentuh pustaka langsung — dan test bisa
/// memasang jawaban palsu lewat [googleSignInServiceProvider] tanpa SDK Google apa pun.
abstract class GoogleSignInService {
  /// Membuka pemilihan akun Google dan mengembalikan ID token.
  ///
  /// Melempar [GoogleSignInCanceledException] kalau pengguna membatalkan,
  /// [GoogleSignInNotConfiguredException] kalau build ini belum punya kredensial OAuth.
  Future<GoogleSignInResult> signIn();
}

class GoogleSignInPlugin implements GoogleSignInService {
  /// `initialize()` hanya boleh dipanggil sekali untuk satu instance (aturan pustaka),
  /// jadi inisialisasinya ditahan sampai driver benar-benar menekan tombol.
  bool _initialized = false;

  @override
  Future<GoogleSignInResult> signIn() async {
    await _ensureInitialized();

    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (error) {
      // Dibataskan ke kode yang diketahui: pesan teknis SDK tidak layak ditampilkan ke
      // driver, tetapi "belum dikonfigurasi" perlu arahan yang jelas.
      throw switch (error.code) {
        GoogleSignInExceptionCode.canceled => GoogleSignInCanceledException(),
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          GoogleSignInNotConfiguredException(),
        _ => GoogleSignInFailedException(error.description),
      };
    }

    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      // Android/iOS selalu mengirim ID token untuk alur ini; kalau tidak, akunnya sedang
      // tidak layak dipakai — server tetap tidak akan menerima apa pun selain token utuh.
      throw GoogleSignInFailedException('ID token Google tidak diterima.');
    }

    return GoogleSignInResult(
      idToken: idToken,
      name: account.displayName,
      email: account.email,
    );
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) return;

    // Kedua nilai kosong = memakai konfigurasi native (`default_web_client_id` di
    // `google-services.json`, `REVERSED_CLIENT_ID` di `Info.plist`) sesuai resep pustaka.
    await GoogleSignIn.instance.initialize(
      clientId: AppConfig.googleClientId,
      serverClientId: AppConfig.googleServerClientId,
    );
    _initialized = true;
  }
}

final googleSignInServiceProvider = Provider<GoogleSignInService>(
  (ref) => GoogleSignInPlugin(),
);
