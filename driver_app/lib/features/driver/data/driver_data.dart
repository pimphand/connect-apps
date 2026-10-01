import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../app/config/app_config.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../../core/repositories/driver_repository.dart';
import '../../auth/data/auth_controller.dart';
import '../../active_order/data/active_order_data.dart';

/// Keadaan aksi toggle Online/Offline.
///
/// Hanya menampung keadaan **aksi** — nilai Online itu sendiri hidup di profil driver
/// (`currentDriverProvider`), karena server yang menentukannya. Menyimpan salinannya di sini
/// akan menciptakan dua sumber kebenaran yang bisa berbeda setelah permintaan gagal.
class AvailabilityState {
  const AvailabilityState({this.busy = false, this.errorMessage});

  final bool busy;
  final String? errorMessage;
}

class AvailabilityController extends StateNotifier<AvailabilityState> {
  AvailabilityController(this._repository, this._auth, this._location, this._push)
    : super(const AvailabilityState());

  final DriverRepository _repository;
  final AuthController _auth;
  final LocationService _location;

  /// Dipakai untuk meminta izin notifikasi di momen yang tepat (lihat `setOnline`).
  final PushNotifications _push;

  /// Menyalakan/mematikan Online. `true` = berhasil.
  Future<bool> setOnline(bool online) async {
    if (state.busy) return false;
    state = const AvailabilityState(busy: true);

    // Izin notifikasi diminta **di sini**, saat niatnya sudah jelas — bukan saat aplikasi
    // pertama dibuka (permintaan tanpa alasan lebih sering ditolak), dan bukan pula sesudah
    // server menyetujui (momen itu bisa tidak pernah tiba).
    //
    // Kenapa tidak sesudahnya: menyalakan Online bisa ditolak — saldo di bawah batas, izin
    // lokasi ditolak, jaringan bermasalah — dan izin notifikasi yang menempel pada keberhasilan
    // berarti driver yang ditolak berkali-kali tidak pernah ditanya sama sekali. Akibatnya
    // Android 13+ membuang setiap notifikasi tanpa galat, dan penyebabnya tak terlihat.
    // Tidak di-`await`: toggle Online tidak boleh ikut lambat/gagal hanya karena dialog izin.
    if (online) unawaited(_push.requestPermission());

    try {
      double? lat;
      double? lng;

      if (online) {
        // Posisi awal ikut dikirim saat menyala: tanpa itu server belum tahu di mana driver
        // berada, sehingga tawaran berbasis radius tidak bisa dihitung sampai laporan pertama
        // datang — driver akan melihat "belum ada order di sekitar" padahal ada order dekat.
        final point = await _location.getCurrentLocation();
        lat = point.latitude;
        lng = point.longitude;
      }

      final profile = await _repository.setAvailability(isOnline: online, lat: lat, lng: lng);
      _auth.updateProfile(profile);
      state = const AvailabilityState();

      return true;
    } on LocationServiceException catch (error) {
      // Izin lokasi ditolak / GPS mati saat mau Online: gagalkan **sebelum** status berubah,
      // supaya penumpang tidak pernah melihat driver "online" yang posisinya tidak diketahui
      // (aturan §12: izin ditolak saat Online → kembalikan ke Offline).
      state = AvailabilityState(errorMessage: error.message);
      return false;
    } on ApiException catch (error) {
      state = AvailabilityState(errorMessage: error.message);
      return false;
    }
  }
}

final availabilityProvider = StateNotifierProvider.autoDispose<AvailabilityController, AvailabilityState>(
  (ref) => AvailabilityController(
    ref.watch(driverRepositoryProvider),
    ref.read(authControllerProvider.notifier),
    ref.watch(locationServiceProvider),
    ref.watch(pushNotificationsProvider),
  ),
);

/// `true` selama posisi driver perlu dilaporkan: sedang Online, atau sedang menjalankan order.
///
/// Aturan §11: `locationProvider` aktif bila `isOnline || activeOrder != null`.
final shouldReportLocationProvider = Provider<bool>((ref) {
  final online = ref.watch(currentDriverProvider)?.profile.isOnline ?? false;
  final hasActiveOrder = ref.watch(activeOrderIdProvider) != null;

  return online || hasActiveOrder;
});

/// Mengirim posisi perangkat ke server secara berkala selama driver dilacak.
///
/// Ini **bukan polling**: yang dikirim adalah data baru hasil pembacaan GPS (posisi yang
/// bergerak), bukan pertanyaan "ada yang berubah?" (§5.3). Karena itu ia berhenti begitu
/// driver Offline dan tidak punya order — walaupun aplikasinya masih terbuka.
///
/// Dua penjaga penting:
///
/// * **Single-flight** — satu laporan yang belum selesai tidak ditumpuk laporan lain; server
///   hanya menyimpan posisi terakhir, jadi antrean panjang justru mengirim posisi basi.
/// * **Throttle waktu** — dinilai dari jam perangkat, bukan "setiap perubahan koordinat",
///   supaya berhenti di lampu merah tidak mengirim puluhan titik per menit.
class DriverLocationReporter {
  DriverLocationReporter(this._repository, this._location);

  final DriverRepository _repository;
  final LocationService _location;

  StreamSubscription<Position>? _subscription;
  DateTime? _lastSentAt;
  bool _sending = false;
  bool _running = false;

  bool get isRunning => _running;

  void start() {
    if (_running) return;
    _running = true;

    // Kegagalan stream (izin dicabut saat berjalan, GPS dimatikan) tidak menjatuhkan apa pun:
    // layar tetap menampilkan order, dan tombol Online-lah yang memberi tahu pengguna.
    _subscription = _location.positionStream().listen(
      _onPosition,
      onError: (_) => stop(),
      cancelOnError: false,
    );
  }

  void stop() {
    _running = false;
    _subscription?.cancel();
    _subscription = null;
  }

  void _onPosition(Position position) {
    final now = DateTime.now();
    final last = _lastSentAt;

    if (last != null && now.difference(last) < AppConfig.locationReportInterval) return;
    if (_sending) return;

    _lastSentAt = now;
    _sending = true;

    // Satu laporan terbaru; yang gagal tidak diulang berkala — laporan 5 detik berikutnya
    // sudah membawa posisi yang lebih benar.
    unawaited(
      _repository
          .reportLocation(lat: position.latitude, lng: position.longitude)
          .catchError((Object _) {})
          .whenComplete(() => _sending = false),
    );
  }
}

/// Pelapor posisi; dibuat selama [shouldReportLocationProvider] `true`.
///
/// Beranda yang menontonnya (`ref.watch(driverLocationReporterProvider)`) — provider ini
/// tidak punya nilai yang ditampilkan, ia murni siklus hidup.
final driverLocationReporterProvider = Provider.autoDispose<DriverLocationReporter>((ref) {
  final reporter = DriverLocationReporter(
    ref.watch(driverRepositoryProvider),
    ref.watch(locationServiceProvider),
  );

  if (ref.watch(shouldReportLocationProvider)) reporter.start();
  ref.onDispose(reporter.stop);

  return reporter;
});
