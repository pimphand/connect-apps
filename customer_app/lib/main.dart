import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/network/token_store.dart';
import 'core/theme/app_theme.dart';
import 'core/notifications/device_token_source.dart';
import 'core/notifications/push_notifications.dart';
import 'core/storage/storage.dart';
import 'features/auth/data/auth_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Edge-to-edge: jendela aplikasi mencakup inset sistem, sehingga latar putih
  // bottom nav (lihat main_navigation_shell.dart) menutup penuh sampai tepi
  // bawah layar — area gesture bar tidak menyisakan jarak. Semua layar sudah
  // menghormati SafeArea/MediaQuery padding.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // `SystemUiOverlayStyle.dark` memakai hitam bawaan (0xFF000000) untuk bar
  // navigasi sistem — pada mode 3-tombol/gesture itu tampil sebagai pita gelap
  // di bawah bottom nav putih. Warnanya disamakan dengan latar navbar dan
  // ikon/tombolnya dibuat gelap karena tema aplikasi terang.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarDividerColor: null,
    ),
  );

  final prefs = await SharedPreferences.getInstance();

  // Token dibaca sebelum app dibangun supaya router sudah tahu status sesi
  // pada frame pertama (tidak ada kedipan layar login).
  final tokenStore = TokenStore(const FlutterSecureStorage());
  await tokenStore.load();

  // Firebase disiapkan sebelum provider dibangun supaya pendaftaran perangkat pertama (saat
  // sesi dipulihkan/masuk) sudah memakai token yang siap. Tanpa berkas konfigurasi Firebase,
  // ini gagal dengan tenang dan fitur notifikasi sekadar tidak aktif — aplikasi tetap normal.
  final push = PushNotifications(FlutterLocalNotificationsPlugin());
  await push.initialize();

  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(prefs),
      tokenStoreProvider.overrideWithValue(tokenStore),
      deviceTokenSourceProvider.overrideWithValue(push),
      // Instance yang sudah diinisialisasi dipakai juga oleh provider: tanpa ini, dompet akan
      // mendengarkan instance kedua yang tidak pernah menerima pesan FCM, sehingga kabar
      // "saldo bertambah" tidak pernah menyegarkan layar.
      pushNotificationsProvider.overrideWithValue(push),
    ],
  );

  await container.read(authControllerProvider.notifier).restore();

  runApp(
    UncontrolledProviderScope(container: container, child: const ConnectApp()),
  );
}
