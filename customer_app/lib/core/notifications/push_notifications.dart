import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router/app_router.dart';
import 'device_token_source.dart';

/// Id kanal notifikasi Android.
///
/// **Harus sama** dengan `CUSTOMER_WALLET_CHANNEL_ID` di server
/// (`admin_api/src/server/push.service.ts`): server menaruh id ini di `android.notification`,
/// dan Android tidak menampilkan notifikasi yang menunjuk kanal yang tidak dikenal.
const customerWalletChannelId = 'connect_wallet';
const customerWalletChannelName = 'Dompet & saldo';

/// Ikon kecil notifikasi Android (lihat `android/app/src/main/res/drawable/ic_notification.png`).
///
/// Android hanya memakai **kanal alpha** ikon ini: gambar berwarna digambar ulang sebagai
/// bulatan putih, jadi berkasnya berupa siluet putih dari simbol logo brand.
const androidNotificationIcon = '@drawable/ic_notification';

/// Tujuan navigasi saat notifikasi diketuk; `null` bila payload bukan tipe yang dikenal.
///
/// Fungsi murni supaya bisa diuji tanpa Firebase: penentu perilaku ketukan adalah `data.type`
/// yang dikirim server, bukan teks `notification`.
String? pushTapTargetFor(Map<String, dynamic> data) => switch (data['type']) {
  'wallet.topup_credited' => AppRoutes.topUpHistory,
  _ => null,
};

/// Satu-satunya penghubung aplikasi penumpang dengan Firebase Messaging.
///
/// **Aman tanpa konfigurasi.** `google-services.json` (Android) dan
/// `GoogleService-Info.plist` (iOS) adalah berkas rahasia per project, jadi mereka tidak ikut
/// di repo. Bila salah satunya belum ada, `Firebase.initializeApp()` gagal dan kelas ini
/// berhenti dengan tenang ([isReady] `false`): tidak ada token yang didaftarkan, tidak ada
/// notifikasi, dan aplikasi berjalan persis seperti sebelumnya (saldonya tetap bisa dibaca
/// saat layar dibuka).
class PushNotifications implements DeviceTokenSource {
  PushNotifications(this._local);

  final FlutterLocalNotificationsPlugin _local;

  bool _ready = false;
  final _tokenRefresh = StreamController<void>.broadcast();
  final _walletUpdated = StreamController<void>.broadcast();

  /// Sinyal "saldo berubah menurut server".
  ///
  /// Dipakai dompet dan riwayat isi saldo untuk membaca ulang begitu kabar push tiba — reaksi
  /// atas satu peristiwa, bukan pembacaan berkala. Kabar ini bisa datang tanpa penumpang
  /// menyentuh aplikasinya (staf menekan **Sinkronkan** di dashboard, atau notifikasi gateway
  /// yang terlambat), jadi tanpa sinyal ini layar akan menampilkan saldo lama.
  Stream<void> get walletUpdated => _walletUpdated.stream;

  void _announceWalletUpdate() {
    if (!_walletUpdated.isClosed) _walletUpdated.add(null);
  }

  /// Firebase siap dipakai (konfigurasi native ada dan inisialisasinya berhasil).
  bool get isReady => _ready;

  @override
  String get platform => Platform.isIOS ? 'ios' : 'android';

  @override
  Stream<void> get tokenRefresh => _tokenRefresh.stream;

  /// Menyiapkan Firebase, kanal notifikasi, dan penanganan ketukan.
  ///
  /// Izin notifikasi diminta lewat [requestPermission] saat pengguna membuka alur isi saldo —
  /// momen yang menjelaskan kenapa izin itu berguna; permintaan izin di pembukaan pertama lebih
  /// sering ditolak dan sulit diulang.
  Future<bool> initialize() async {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      // Tanpa berkas konfigurasi Firebase: fitur push mati, aplikasi tetap jalan.
      _ready = false;
      return false;
    }

    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(androidNotificationIcon),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (_) => openFromNotification(null),
      );

      // Kanalnya dibuat aplikasi agar namanya berbahasa Indonesia; kalau tidak, FCM membuat
      // kanal bawaan bernama "Miscellaneous" dengan prioritas default.
      final android = _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          customerWalletChannelId,
          customerWalletChannelName,
          description: 'Saldo ConnectPay bertambah.',
          importance: Importance.high,
        ),
      );

      final messaging = FirebaseMessaging.instance;

      // Saat aplikasi di depan, layar sudah menampilkan saldonya — jangan tampilkan notifikasi
      // kedua. `onMessage` tetap didengar untuk **datanya**, bukan tampilannya.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      FirebaseMessaging.onMessage.listen(_onForegroundMessage);

      // Token FCM bisa dirotasi kapan saja; pemiliknya (`DeviceRegistrar`) yang mendaftar ulang.
      messaging.onTokenRefresh.listen((_) {
        if (_tokenRefresh.isClosed) return;
        _tokenRefresh.add(null);
      });

      // Ketukan saat aplikasi hidup di latar belakang.
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        openFromNotification(message.data);
      });

      // Aplikasi dibuka dari kondisi mati karena notifikasi.
      final initial = await messaging.getInitialMessage();
      if (initial != null) openFromNotification(initial.data);

      _ready = true;
      return true;
    } catch (_) {
      _ready = false;
      return false;
    }
  }

  /// Meminta izin notifikasi — dipanggil saat pengguna membuka alur isi saldo.
  ///
  /// Ditolak bukan kegagalan: saldo tetap bertambah dan terlihat saat layar dibuka.
  Future<void> requestPermission() async {
    if (!_ready) return;

    try {
      await FirebaseMessaging.instance.requestPermission();
    } catch (_) {
      // Diabaikan dengan sengaja.
    }
  }

  @override
  Future<String?> token() async {
    if (!_ready) return null;

    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  /// Notifikasi yang tiba saat aplikasi di depan: cukup danai sinyal dompet.
  void _onForegroundMessage(RemoteMessage message) {
    if (message.data['type'] == 'wallet.topup_credited') _announceWalletUpdate();
  }

  /// Membuka layar yang dirujuk sebuah notifikasi.
  void openFromNotification(Map<String, dynamic>? data) {
    if (data == null) {
      AppRouting.router?.go(AppRoutes.home);
      return;
    }

    // Dompet disegarkan juga di jalur ini: layarnya dibuka dari keadaan sebelumnya, dan tanpa
    // ini angkanya baru berubah setelah pengguna menarik untuk menyegarkan.
    if (data['type'] == 'wallet.topup_credited') _announceWalletUpdate();

    final target = pushTapTargetFor(data);
    if (target == null) return;

    AppRouting.router?.go(target);
  }

  /// Menutup stream; dipakai pengujian dan tidak dipanggil di alur normal.
  Future<void> dispose() async {
    await _tokenRefresh.close();
    await _walletUpdated.close();
  }
}

final pushNotificationsProvider = Provider<PushNotifications>((ref) {
  return PushNotifications(FlutterLocalNotificationsPlugin());
});
