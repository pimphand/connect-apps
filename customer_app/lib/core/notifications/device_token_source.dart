import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sumber token perangkat untuk notifikasi push.
///
/// Dipisah dari `DeviceRegistrar` dan dari implementasinya supaya jalur pendaftaran tidak
/// bergantung pada Firebase: hari ini implementasinya token FCM (`PushNotifications`), tetapi
/// kontraknya hanya "berikan token, beri tahu kalau berubah". Kalau kelak provider push
/// berganti, yang berubah hanya implementasinya — repository, endpoint `/api/v1/devices`, dan
/// tabel `customer_devices` tidak ikut berubah.
abstract class DeviceTokenSource {
  /// Token yang didaftarkan ke server, atau `null` bila belum bisa diperoleh (mis. perangkat
  /// belum dikonfigurasi Firebase, atau izin notifikasi ditolak).
  ///
  /// `null` berarti "tidak ada yang perlu didaftarkan" — bukan kesalahan.
  Future<String?> token();

  /// `android` / `ios` — cocok dengan enum `device_platform` di server.
  String get platform;

  /// Berdenyut saat token berubah (FCM merotasinya). `DeviceRegistrar` menyimaknya supaya
  /// perangkat baru terdaftar tanpa menunggu pengguna keluar-masuk lagi.
  Stream<void> get tokenRefresh;
}

/// Sumber token cadangan saat `main()` tidak memasang implementasi.
///
/// Mengembalikan `null` (tidak ada token) — perilaku yang persis sama dengan Firebase yang
/// belum dikonfigurasi: tidak ada yang didaftarkan dan aplikasi tetap jalan. Dipakai oleh
/// pengujian dan jalur yang tidak melewati `main()`; aplikasi sungguhan menggantinya dengan
/// instance `PushNotifications` yang sudah diinisialisasi.
class _NoDeviceTokenSource implements DeviceTokenSource {
  const _NoDeviceTokenSource();

  @override
  Future<String?> token() async => null;

  @override
  String get platform => 'android';

  @override
  Stream<void> get tokenRefresh => const Stream<void>.empty();
}

/// Diisi di `main()` dengan instance yang sudah diinisialisasi.
///
/// Pola ini sama dengan `preferencesProvider`/`tokenStoreProvider`: nilainya baru ada setelah
/// proses awal selesai, dan lapisan yang membutuhkannya tidak boleh membangunnya sendiri —
/// kalau tidak, akan ada dua instance yang berbeda pendapat soal kesiapan Firebase.
final deviceTokenSourceProvider = Provider<DeviceTokenSource>((ref) {
  return const _NoDeviceTokenSource();
});
