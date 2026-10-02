import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/network/token_store.dart';
import 'core/notifications/device_token_source.dart';
import 'core/notifications/push_notifications.dart';
import 'core/storage/storage.dart';
import 'features/auth/data/auth_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  runApp(UncontrolledProviderScope(container: container, child: const ConnectApp()));
}
