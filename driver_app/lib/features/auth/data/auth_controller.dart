import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/driver_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/token_store.dart';
import '../../../core/notifications/device_registrar.dart';
import '../../../core/repositories/driver_repository.dart';

/// Status sesi driver.
///
/// Bentuknya sama dengan pola `customer_app` (sealed class + `StateNotifier`) supaya satu tim
/// memegang satu pola; yang berbeda hanya isi sesinya — profil driver, bukan profil penumpang.
sealed class AuthState {
  const AuthState();
}

/// Sesi sedang dipulihkan dari secure storage (tampilkan splash, jangan layar login).
final class AuthRestoring extends AuthState {
  const AuthRestoring();
}

final class AuthSignedOut extends AuthState {
  const AuthSignedOut({this.message});

  /// Terisi kalau driver keluar karena sesinya ditolak server, bukan karena menekan Keluar.
  final String? message;
}

final class AuthSignedIn extends AuthState {
  const AuthSignedIn(this.driver);

  /// `GET /api/v1/driver/me` — bukan hanya profil, tetapi juga dokumen & status verifikasi.
  ///
  /// Dipakai langsung sebagai dasar layar "menunggu verifikasi"/"ditangguhkan" dan kartu
  /// profil, jadi status akun dan datanya selalu berasal dari satu bacaan server yang sama
  /// (tidak ada dua sumber yang bisa berbeda pendapat soal status verifikasi).
  final DriverDetail driver;
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._repository, this._tokens, this._devices)
      : super(const AuthRestoring());

  final DriverRepository _repository;
  final TokenStore _tokens;

  /// Mendaftarkan perangkat untuk notifikasi push setelah sesi terbentuk.
  ///
  /// Pendaftaran hanya dilakukan di momen "sesi baru terbentuk" (masuk/daftar), **bukan**
  /// setiap aplikasi dibuka: token tidak berubah-ubah, dan memanggilnya berkala hanya
  /// membuang baterai. Saat Firebase Messaging ditambahkan, pembaruan token datang sebagai
  /// event dari pustakanya sendiri — bukan dari pembacaan berkala (§5.3).
  final DeviceRegistrar _devices;

  /// Dipanggil sekali saat app dibuka: token di storage dipakai untuk mengambil profil driver.
  ///
  /// Token yang tersimpan tetapi ditolak server (dicabut, driver di-suspend) menghasilkan
  /// [AuthSignedOut] dengan pesan — bukan layar kosong tanpa penjelasan.
  Future<void> restore() async {
    if (!_tokens.hasToken) {
      state = const AuthSignedOut();
      return;
    }

    state = const AuthRestoring();

    try {
      state = AuthSignedIn(await _repository.me());

      // Perangkat didaftarkan juga di sini, bukan hanya saat masuk/daftar.
      //
      // Tanpa ini, driver yang sudah masuk sebelum fitur notifikasi ada — atau yang sesinya
      // pulih dari storage setiap kali aplikasi dibuka tanpa pernah menekan Masuk lagi — tidak
      // pernah mendaftarkan tokennya. Server lalu tidak punya alamat tujuan, dan gejalanya persis
      // "notifikasi tidak muncul", tanpa satu pun galat di mana pun.
      await _devices.register();
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        await _tokens.clear();
        state = const AuthSignedOut(message: 'Sesi berakhir, silakan masuk kembali');
      } else {
        // Server/jaringan bermasalah: token masih ada, tetapi status akun belum pasti.
        state = const AuthSignedOut(message: 'Gagal memuat profil driver');
      }
    }
  }

  /// Melempar [ApiException] supaya layar login bisa menampilkan pesannya apa adanya
  /// (`LOGIN_FAILED`, `ACCOUNT_LOCKED`, `RATE_LIMITED`, `DRIVER_SUSPENDED`, …).
  Future<void> signIn({required String phone, required String password}) async {
    await _startSession(await _repository.login(phone: phone, password: password));
  }

  /// Masuk **atau** daftar lewat Google — tergantung apakah akun Google itu sudah punya
  /// baris driver (pola register-or-login di server).
  ///
  /// Kalau belum ada, server menjawab `GOOGLE_PROFILE_REQUIRED` dan tidak membuat apa pun.
  /// Kode itu diteruskan apa adanya supaya layar login bisa menampilkan formulir pendaftaran
  /// (isi awalnya nama/email Google) lalu mengulang permintaan ini bersama data kendaraan
  /// yang lengkap.
  Future<void> signInWithGoogle({
    required String idToken,
    String? name,
    String? phone,
    String? plateNumber,
    String? vehicleType,
  }) async {
    await _startSession(
      await _repository.googleSignIn(
        idToken: idToken,
        name: name,
        phone: phone,
        plateNumber: plateNumber,
        vehicleType: vehicleType,
      ),
    );
  }

  /// Menyimpan sesi baru dan membawa state ke [AuthSignedIn].
  ///
  /// Satu tempat untuk masuk/daftar — telepon maupun Google — supaya urutannya selalu sama:
  /// token lama dibuang **sebelum** yang baru disimpan (sesi sebelumnya tidak boleh tertinggal
  /// di storage; server juga sudah mencabut refresh token lamanya saat login), lalu profil
  /// dibaca ulang sekali dan perangkat didaftarkan untuk notifikasi.
  Future<void> _startSession(DriverAuthSession session) async {
    await _tokens.clear();
    await _tokens.save(
      TokenPair(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        expiresAt: DateTime.now().add(Duration(seconds: session.expiresIn)),
      ),
    );

    // Login hanya mengembalikan `DriverDTO`; detail (dokumen + ringkasan) diambil sekali lagi
    // supaya state sesi selalu berbentuk [DriverDetail] — sama seperti hasil `restore()`.
    state = AuthSignedIn(
      DriverDetail(
        profile: session.driver,
        documents: const [],
        completedOrders: 0,
        cancelledOrders: 0,
      ),
    );

    await refreshProfile();
    await _devices.register();
  }

  /// Mendaftar dari aplikasi. Sama seperti [signIn], sesi langsung disimpan supaya driver
  /// dibawa ke langkah berikutnya (unggah dokumen) tanpa masuk ulang.
  ///
  /// Akun barunya berstatus `pending`, jadi router akan menahannya di layar menunggu
  /// verifikasi — dan justru di sanalah unggah dokumen tersedia.
  Future<void> register({
    required String name,
    required String phone,
    required String password,
    required String plateNumber,
    String vehicleType = 'motor',
  }) async {
    await _startSession(
      await _repository.register(
        name: name,
        phone: phone,
        password: password,
        plateNumber: plateNumber,
        vehicleType: vehicleType,
      ),
    );
  }

  /// Memuat ulang profil dari server. Kegagalannya tidak mengeluarkan driver — paling buruk
  /// data yang tampil sedikit tertinggal.
  Future<void> refreshProfile() async {
    if (state is! AuthSignedIn) return;

    try {
      state = AuthSignedIn(await _repository.me());
    } on ApiException {
      // diabaikan dengan sengaja
    }
  }

  /// Menyimpan profil terbaru setelah aksi yang mengubahnya (toggle Online, dsb).
  ///
  /// Dipakai supaya satu tindakan tidak perlu memanggil `GET /driver/me` lagi hanya untuk
  /// menyegarkan `is_online`/`status` yang sudah dikirim balik oleh aksi itu sendiri.
  void updateProfile(DriverProfile profile) {
    final current = state;
    if (current is! AuthSignedIn) return;

    state = AuthSignedIn(current.driver.copyWith(profile: profile));
  }

  /// Menandai driver kembali Offline karena keputusan server (kanal tawaran mengabarkan
  /// `driver.offline`, mis. saldo di bawah batas setelah perjalanan selesai).
  ///
  /// Salinannya diperbarui **tanpa** memanggil `GET /driver/me`: keadaannya sudah dikirim
  /// oleh event itu sendiri, dan permintaannya akan sia-sia — yang berubah hanya satu bit.
  void markOffline() {
    final current = state;
    if (current is! AuthSignedIn) return;
    if (!current.driver.profile.isOnline) return;

    state = AuthSignedIn(
      current.driver.copyWith(profile: current.driver.profile.copyWith(isOnline: false)),
    );
  }

  /// Mengganti seluruh detail (mis. hasil unggah dokumen yang membawa status verifikasi
  /// terbaru), tanpa perlu memanggil ulang `GET /driver/me`.
  void updateDetail(DriverDetail detail) {
    if (state is! AuthSignedIn) return;

    state = AuthSignedIn(detail);
  }

  Future<void> signOut() async {
    // Perangkat dilupakan **sebelum** token sesi dicabut: sesudah `logout()` permintaan ini
    // akan ditolak, dan ponselnya tetap menerima notifikasi order milik driver ini.
    await _devices.forget();
    await _repository.logout();
    await _tokens.clear();
    state = const AuthSignedOut();
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(
    ref.watch(driverRepositoryProvider),
    ref.watch(tokenStoreProvider),
    ref.watch(deviceRegistrarProvider),
  );
});

/// Profil driver yang sedang masuk beserta detail/verifikasinya (`null` kalau belum masuk).
final currentDriverProvider = Provider<DriverDetail?>((ref) {
  final state = ref.watch(authControllerProvider);
  return state is AuthSignedIn ? state.driver : null;
});

/// Status akun driver yang sedang masuk; `null` = belum masuk.
///
/// Dipakai router untuk memutuskan apakah driver boleh masuk ke beranda (`active`) atau
/// harus berhenti di layar "menunggu verifikasi" (`pending`).
final driverAccountStatusProvider = Provider<DriverAccountStatus?>((ref) {
  return ref.watch(currentDriverProvider)?.profile.status;
});
