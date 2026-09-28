import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/data/mock_booking_repository.dart';
import 'core/storage/storage.dart';
import 'features/booking/data/booking_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();

  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(prefs),
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
    ],
  );

  runApp(      UncontrolledProviderScope(container: container, child: const ConnectApp()),
  );
}
