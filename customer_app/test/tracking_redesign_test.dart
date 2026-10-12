// R3 tracking (§6 `docs/customer_app_redesign.md`): chip progres & baris ETA tidak
// "loncat" — label/status berganti lewat `AnimatedContainer` + `CrossfadeText` — dan
// tombol aksi memakai `AppIcons` (chat/telepon seragam, §4.3).
//
// Repository & kanal realtime di-override: tanpa jaringan, tanpa WebSocket sungguhan.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/core/realtime/ws_realtime_service.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/core/theme/app_icons.dart';
import 'package:connect/core/widgets/crossfade_text.dart';
import 'package:connect/features/driver_tracking/presentation/driver_tracking_screen.dart';

/// Kanal realtime palsu: stream sunyi, tanpa WebSocket (test tidak boleh menyentuh jaringan).
class _FakeRealtime implements RealtimeService {
  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => RealtimeConnectionState.idle;

  @override
  Future<void> subscribeToOrder(String orderId) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {
    await _events.close();
    await _connection.close();
  }
}

Future<void> _pumpTracking(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
      realtimeServiceFactoryProvider.overrideWithValue(() => _FakeRealtime()),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: DriverTrackingScreen(orderId: 'order-1'),
      ),
    ),
  );

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Selesaikan pemuatan snapshot (getOrder 250 ms + track 200 ms) dan timer lain.
Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Lepas layar + timer pemuatan tile peta sebelum test berakhir.
Future<void> _disposeScreen(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('chip progres & ETA bergerak halus (AnimatedContainer + CrossfadeText)', (
    tester,
  ) async {
    await _pumpTracking(tester);
    await _drain(tester);

    // Chip progres: label berisi ETA dari snapshot track — wujudnya container beranimasi
    // berisi teks crossfade, bukan Container/Text polos yang mendadak berganti.
    final chip = find.ancestor(
      of: find.textContaining('Driver tiba dalam'),
      matching: find.byType(AnimatedContainer),
    );
    expect(chip, findsOneWidget, reason: 'chip progres ditandai AnimatedContainer');
    expect(
      find.descendant(of: chip, matching: find.byType(CrossfadeText)),
      findsOneWidget,
      reason: 'label chip berganti lewat crossfade, bukan loncat',
    );

    // Baris ETA: sisa jarak & waktu sama-sama crossfade.
    expect(
      find.descendant(
        of: find.byType(CrossfadeText),
        matching: find.textContaining('Sisa'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(CrossfadeText),
        matching: find.textContaining('Sampai tujuan'),
      ),
      findsOneWidget,
    );

    await _disposeScreen(tester);
  });

  testWidgets('tombol aksi pelacakan memakai AppIcons (chat & telepon seragam)', (
    tester,
  ) async {
    await _pumpTracking(tester);
    await _drain(tester);

    expect(find.text('Hubungi'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.byIcon(AppIcons.chatBubble), findsOneWidget);
    expect(find.byIcon(AppIcons.phone), findsOneWidget);

    await _disposeScreen(tester);
  });
}
