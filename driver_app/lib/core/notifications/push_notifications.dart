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
/// **Harus sama** dengan `DRIVER_OFFER_CHANNEL_ID` di server
/// (`admin_api/src/server/push.service.ts`): server menaruh id ini di `android.notification`,
/// dan Android tidak menampilkan notifikasi yang menunjuk kanal yang tidak dikenal.
const driverOfferChannelId = 'connect_orders';
const driverOfferChannelName = 'Tawaran order';

/// Tujuan navigasi saat notifikasi tawaran diketuk; `null` bila payload bukan tawaran.
///
/// Fungsi murni supaya bisa diuji tanpa Firebase: penentu perilaku ketukan adalah `data.type`
/// yang dikirim server (lihat `push.service.ts`), bukan teks `notification`.
String? offerTapTargetFor(Map<String, dynamic> data) {
  if (data['type'] != 'order.available') return null;
  return AppRoutes.home;
}

/// Satu-satunya penghubung aplikasi dengan Firebase Messaging.
///
/// Firebase dipilih (bukan jalur tanpa Firebase) karena hanya push sistem yang tetap sampai
/// saat OS membunuh aplikasi — perbandingannya ada di `docs/phase2_notifikasi.md` §4.
///
/// **Aman tanpa konfigurasi.** `google-services.json` (Android) dan `GoogleService-Info.plist`
/// (iOS) adalah berkas rahasia per project, jadi mereka tidak ikut di repo. Bila salah satunya
/// belum ada, `Firebase.initializeApp()` gagal dan kelas ini berhenti dengan tenang
/// ([isReady] `false`): tidak ada token yang didaftarkan, tidak ada notifikasi, dan aplikasi
/// berjalan persis seperti sebelumnya (order tetap datang lewat kanal realtime).
class PushNotifications implements DeviceTokenSource {
  PushNotifications(this._local);

  final FlutterLocalNotificationsPlugin _local;

  bool _ready = false;
  final _tokenRefresh = StreamController<void>.broadcast();

  /// Firebase siap dipakai (konfigurasi native ada dan inisialisasinya berhasil).
  bool get isReady => _ready;

  @override
  String get platform => Platform.isIOS ? 'ios' : 'android';

  @override
  Stream<void> get tokenRefresh => _tokenRefresh.stream;

  /// Menyiapkan Firebase, kanal notifikasi, dan penanganan ketukan.
  ///
  /// Sengaja **tidak** meminta izin notifikasi di sini: izin diminta saat driver menyalakan
  /// Online (`AvailabilityController`), momen yang menjelaskan kenapa izin itu berguna —
  /// permintaan izin di pembukaan pertama lebih sering ditolak dan sulit diulang.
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
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (_) => openOffersFromNotification(null),
      );

      // Kanalnya dibuat aplikasi agar namanya berbahasa Indonesia; kalau tidak, FCM membuat
      // kanal bawaan bernama "Miscellaneous" dengan prioritas default.
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              driverOfferChannelId,
              driverOfferChannelName,
              description: 'Order baru di sekitar Anda.',
              importance: Importance.high,
            ),
          );

      final messaging = FirebaseMessaging.instance;

      // Saat aplikasi di depan, kanal realtime sudah menampilkan tawaran di layar — jadi
      // jangan tampilkan notifikasi kedua (aturan yang sama seperti `docs/phase2_notifikasi.md`
      // §3). `onMessage` sengaja tidak dipakai untuk apa pun.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      // Token FCM bisa dirotasi kapan saja; pemiliknya (`DeviceRegistrar`) yang mendaftar ulang.
      messaging.onTokenRefresh.listen((_) {
        if (_tokenRefresh.isClosed) return;
        _tokenRefresh.add(null);
      });

      // Ketukan saat aplikasi hidup di latar belakang.
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        openOffersFromNotification(message.data);
      });

      // Aplikasi dibuka dari kondisi mati karena notifikasi.
      final initial = await messaging.getInitialMessage();
      if (initial != null) openOffersFromNotification(initial.data);

      _ready = true;
      return true;
    } catch (_) {
      _ready = false;
      return false;
    }
  }

  /// Meminta izin notifikasi — dipanggil saat driver Online, bukan saat aplikasi dibuka.
  ///
  /// Ditolak bukan kegagalan: perilaku lama (kanal realtime saat aplikasi terbuka) tetap
  /// berlaku, dan driver tidak boleh dihalangi hanya karena menolak notifikasi.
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

  /// Membuka beranda untuk notifikasi tawaran.
  ///
  /// Beranda mengambil snapshot tawaran saat dibuka (`OffersController`), jadi membuka rutenya
  /// sudah cukup untuk menampilkan kartu yang dimaksud — tidak ada logika daftar tawaran kedua
  /// di sini. Bila aplikasi mati dan dibuka dari notifikasi, beranda memang belum ada, dan
  /// snapshotnya diambil saat itu juga.
  void openOffersFromNotification(Map<String, dynamic>? data) {
    if (data != null && offerTapTargetFor(data) == null) return;
    AppRouting.router?.go(AppRoutes.home);
  }

  /// Menutup stream; dipakai pengujian dan tidak dipanggil di alur normal (layanan ini hidup
  /// selama aplikasi berjalan).
  Future<void> dispose() => _tokenRefresh.close();
}

final pushNotificationsProvider = Provider<PushNotifications>((ref) {
  return PushNotifications(FlutterLocalNotificationsPlugin());
});
