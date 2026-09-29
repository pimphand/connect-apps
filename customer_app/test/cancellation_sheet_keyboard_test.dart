// Regresi bug: saat pengguna menulis alasan pembatalan, papan ketik menutupi
// kolom teks dan tombol konfirmasi — `showModalBottomSheet` mengunci isi sheet di
// dasar layar dan tidak mengangkatnya saat papan ketik muncul.
//
// Test ini mengunci perilaku barunya:
// 1. isi sheet bergeser ke atas setinggi papan ketik,
// 2. tombol konfirmasi selalu berada di area yang terlihat,
// 3. kolom teks bisa dijangkau dan menggulir ke area pandang.
//
// Repository & kanal realtime di-override supaya tidak menyentuh jaringan, dan
// kanal tiruannya sengaja tidak memakai timer (tidak ada ping/reconnect/polling)
// agar test tidak menunggu waktu nyata.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/core/realtime/ws_realtime_service.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/cancellation/presentation/cancellation_sheet.dart';

/// Kanal yang hanya melaporkan "tersambung" — cukup supaya controller pelacakan
/// tidak menyalakan polling berkala (timer) di dalam test.
class _SilentRealtimeService implements RealtimeService {
  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => RealtimeConnectionState.connected;

  @override
  Future<void> subscribeToOrder(String orderId) async {
    if (!_connection.isClosed) {
      _connection.add(RealtimeConnectionState.connected);
    }
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {
    await _events.close();
    await _connection.close();
  }
}

/// Tinggi papan ketik (logika piksel) yang disimulasikan.
const _keyboardHeight = 300.0;

/// Ukuran layar uji: 400 × 800 logika piksel (seukuran ponsel).
const _screen = Size(400, 800);

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
        realtimeServiceFactoryProvider.overrideWithValue(_SilentRealtimeService.new),
      ],
    );
  });

  tearDown(() => container.dispose());

  /// Membuka sheet persis seperti ketiga pemanggil di aplikasi
  /// (`isScrollControlled: true`, latar transparan).
  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => const CancellationSheet(orderId: 'order-uji'),
                  ),
                  child: const Text('buka'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('buka'));
    // Animasi masuk + `GET /orders/{id}` dari repository tiruan.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  FilledButton confirmButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton));

  /// Menutup test tanpa timer menggantung: buang pohon widget (provider
  /// autoDispose ikut dilepas) lalu majukan waktu supaya permintaan tiruan yang
  /// masih berjalan selesai.
  Future<void> closeSheet(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('isi sheet dan tombol konfirmasi tetap di atas papan ketik', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = _screen;
    addTearDown(tester.view.reset);

    await openSheet(tester);

    // Papan ketik muncul (mis. pengguna mengetuk kolom alasan).
    tester.view.viewInsets = const FakeViewPadding(bottom: _keyboardHeight);
    await tester.pump();

    await tester.tap(find.text('Alasan lain'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final visibleBottom = _screen.height - _keyboardHeight;
    final fieldRect = tester.getRect(find.byType(TextField));
    final buttonRect = tester.getRect(find.byType(FilledButton));

    // Tanpa perbaikan, keduanya berada di bawah papan ketik (y ≈ 800).
    expect(
      fieldRect.bottom,
      lessThanOrEqualTo(visibleBottom),
      reason: 'kolom alasan tidak boleh tertutup papan ketik',
    );
    expect(
      buttonRect.bottom,
      lessThanOrEqualTo(visibleBottom),
      reason: 'tombol konfirmasi harus tetap terlihat saat menulis alasan',
    );

    // Keduanya berada di dalam layar (tidak terdorong ke atas) dan tidak
    // saling menimpa: kolom alasan tepat di atas tombol konfirmasi.
    expect(fieldRect.top, greaterThanOrEqualTo(0));
    expect(buttonRect.top, greaterThanOrEqualTo(fieldRect.bottom));

    // Papan ketik tidak memotong isi: judul masih terlihat.
    expect(tester.getTopLeft(find.text('Kenapa dibatalkan?')).dy, greaterThanOrEqualTo(0));

    await closeSheet(tester);
  });

  testWidgets('alasan bawaan langsung mengaktifkan tombol konfirmasi', (tester) async {
    await openSheet(tester);

    expect(confirmButton(tester).onPressed, isNull);

    await tester.tap(find.text('Berubah pikiran'));
    await tester.pump();

    expect(confirmButton(tester).onPressed, isNotNull);

    await closeSheet(tester);
  });

  testWidgets('alasan "Alasan lain" baru aktif setelah 5 karakter', (tester) async {
    await openSheet(tester);

    await tester.tap(find.text('Alasan lain'));
    await tester.pump();

    // Server menuntut alasan minimal 5 karakter → 4 karakter masih ditolak.
    await tester.enterText(find.byType(TextField), 'sala');
    await tester.pump();
    expect(confirmButton(tester).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'salah titik jemput');
    await tester.pump();
    expect(confirmButton(tester).onPressed, isNotNull);

    await closeSheet(tester);
  });
}
