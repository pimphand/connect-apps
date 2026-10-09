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

/// Kanal untuk kabar dompet — terpisah dari kanal tawaran.
///
/// Android mengelompokkan notifikasi per kanal dan pengguna bisa mematikan salah satunya: kalau
/// kabar "saldo bertambah" ikut menumpang di kanal tawaran, mematikan notifikasi order berarti
/// juga tidak diberi tahu soal uang.
const driverWalletChannelId = 'connect_wallet';
const driverWalletChannelName = 'Dompet & saldo';

/// Ikon kecil notifikasi Android (lihat `android/app/src/main/res/drawable/ic_notification.png`).
///
/// Android hanya memakai **kanal alpha** ikon ini: gambar berwarna digambar ulang sebagai
/// bulatan putih, jadi berkasnya sengaja berupa siluet putih dari simbol logo brand. Nama
/// resource yang sama juga didaftarkan sebagai `com.google.firebase.messaging.default_notification_icon`
/// di `AndroidManifest.xml` — notifikasi yang digambar FCM sendiri (aplikasi di latar belakang
/// atau mati) memakai ikon yang sama, bukan ikon launcher bawaan.
const androidNotificationIcon = '@drawable/ic_notification';

/// Tujuan navigasi saat notifikasi diketuk; `null` bila payload bukan tipe yang dikenal.
///
/// Fungsi murni supaya bisa diuji tanpa Firebase: penentu perilaku ketukan adalah `data.type`
/// yang dikirim server (lihat `push.service.ts`), bukan teks `notification`.
String? pushTapTargetFor(Map<String, dynamic> data) => switch (data['type']) {
  'order.available' => AppRoutes.home,
  'wallet.topup_credited' => AppRoutes.wallet,
  // Notifikasi percobaan dari dashboard `/simulasi`: yang diuji adalah "apakah pesannya sampai",
  // jadi ketukan cukup membuka beranda — sekaligus membuktikan jalur ketukannya ikut hidup.
  'diagnostic.push_test' => AppRoutes.home,
  _ => null,
};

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
  final _walletUpdated = StreamController<void>.broadcast();
  final _orderTapped = StreamController<void>.broadcast();

  /// Sinyal "ketukan notifikasi tawaran order".
  ///
  /// Ketukan hanya membuka beranda (`pushTapTargetFor`), tetapi daftar tawaran di beranda
  /// bisa saja sudah basi: notifikasi bisa merujuk order yang tiba saat aplikasi berada di
  /// latar belakang, dan kartunya sempat hilang karena jendela tawaran. Sinyal inilah yang
  /// membuat `offersProvider` menyegarkan snapshotnya begitu beranda terbuka
  /// (`docs/phase2_notifikasi.md` §3: ketukan memicu `refresh()` yang sudah ada).
  Stream<void> get orderTapped => _orderTapped.stream;

  void _announceOrderTapped() {
    if (!_orderTapped.isClosed) _orderTapped.add(null);
  }

  /// Sinyal "saldo dompet berubah menurut server".
  ///
  /// Dipakai dompet untuk membaca ulang saldonya begitu kabar push tiba — reaksi atas satu
  /// peristiwa, bukan pembacaan berkala (§5.3). Notifikasi ini bisa datang tanpa driver
  /// menyentuh aplikasinya sama sekali (staf menekan Sinkronkan di dashboard, atau notifikasi
  /// gateway yang terlambat), jadi tanpa sinyal ini layar akan terus menampilkan saldo lama.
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
          driverOfferChannelId,
          driverOfferChannelName,
          description: 'Order baru di sekitar Anda.',
          importance: Importance.high,
        ),
      );

      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          driverWalletChannelId,
          driverWalletChannelName,
          description: 'Saldo dompet bertambah.',
          importance: Importance.high,
        ),
      );

      final messaging = FirebaseMessaging.instance;

      // Saat aplikasi di depan, kanal realtime sudah menampilkan tawaran di layar — jadi
      // jangan tampilkan notifikasi kedua (aturan yang sama seperti `docs/phase2_notifikasi.md`
      // §3).
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      // Karena bannernya disembunyikan, `onMessage` tetap didengar — untuk **datanya**, bukan
      // untuk tampilannya: dompet disegarkan seketika sehingga angka di layar ikut berubah.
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

  /// Notifikasi yang tiba saat aplikasi di depan.
  ///
  /// Hanya kabar dompet yang ditindaklanjuti di sini. Untuk tawaran, kanal realtime sudah
  /// menaruh kartunya di layar, jadi tidak ada yang perlu dilakukan.
  void _onForegroundMessage(RemoteMessage message) {
    if (message.data['type'] == 'wallet.topup_credited') _announceWalletUpdate();
  }

  /// Membuka layar yang dirujuk sebuah notifikasi.
  ///
  /// Beranda mengambil snapshot tawaran saat dibuka (`OffersController`) dan layar dompet
  /// membaca saldonya saat dibuka (`walletProvider`), jadi membuka rutenya sudah cukup — tidak
  /// ada logika daftar/dompet kedua di sini. Bila aplikasi mati dan dibuka dari notifikasi,
  /// layar itu memang belum ada, dan datanya diambil saat itu juga.
  ///
  /// Untuk tawaran, satu hal tambahan dilakukan: [orderTapped] diumumkan supaya `offersProvider`
  /// ikut menyegarkan snapshot — pelengkap yang dibutuhkan saat provider sudah hidup dengan
  /// isi daftar lama (mis. kartu tawaran sudah hilang karena jendelanya lewat).
  void openFromNotification(Map<String, dynamic>? data) {
    if (data == null) {
      AppRouting.router?.go(AppRoutes.home);
      return;
    }

    final target = pushTapTargetFor(data);
    if (target == null) return;

    // Dompet disegarkan juga di jalur ini: layarnya dibuka dari keadaan sebelumnya, dan tanpa
    // ini angkanya baru berubah setelah pengguna menarik untuk menyegarkan.
    if (data['type'] == 'wallet.topup_credited') _announceWalletUpdate();

    // Tawaran: daftar tawaran harus menanyakan ulang isi servernya — isi lokal bisa saja sudah
    // kedaluwarsa atau belum pernah menerima order yang barusan dibuat.
    if (data['type'] == 'order.available') _announceOrderTapped();

    AppRouting.router?.go(target);
  }

  /// Menutup stream; dipakai pengujian dan tidak dipanggil di alur normal (layanan ini hidup
  /// selama aplikasi berjalan).
  Future<void> dispose() async {
    await _tokenRefresh.close();
    await _walletUpdated.close();
    await _orderTapped.close();
  }
}

final pushNotificationsProvider = Provider<PushNotifications>((ref) {
  return PushNotifications(FlutterLocalNotificationsPlugin());
});
