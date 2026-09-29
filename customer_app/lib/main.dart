import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/network/token_store.dart';
import 'core/storage/storage.dart';
import 'features/auth/data/auth_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();

  // Token dibaca sebelum app dibangun supaya router sudah tahu status sesi
  // pada frame pertama (tidak ada kedipan layar login).
  final tokenStore = TokenStore(const FlutterSecureStorage());
  await tokenStore.load();

  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(prefs),
      tokenStoreProvider.overrideWithValue(tokenStore),
    ],
  );

  await container.read(authControllerProvider.notifier).restore();

  runApp(UncontrolledProviderScope(container: container, child: const ConnectApp()));
}
