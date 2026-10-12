// R3 Aktivitas (§6 `docs/customer_app_redesign.md`):
// 1. kartu masuk berjenjang — maksimal 6 elemen, jeda 30 ms (`EnterIn`),
// 2. ikon status terminal di badge: `check_circle` (selesai) / `error_outline` (batal),
// 3. filter tetap 4 tab (struktur tidak bergesar; indikator TabBar beranimasi bawaan).
//
// Repository di-override supaya test tidak menyentuh jaringan.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/core/theme/app_icons.dart';
import 'package:connect/core/widgets/enter_in.dart';
import 'package:connect/core/widgets/order_status_badge.dart';
import 'package:connect/features/activity/presentation/activity_screen.dart';

ApiOrder _order(String id, OrderStatus status) => ApiOrder(
  id: id,
  code: 'ORD-$id',
  status: status,
  serviceType: 'motor',
  pickup: const ApiLocation(
    address: 'Jl. Braga No. 5',
    lat: -6.9147,
    lng: 107.6098,
  ),
  drop: const ApiLocation(
    address: 'Jl. Merdeka No. 5',
    lat: -6.9271,
    lng: 107.6330,
  ),
  total: 12500,
  createdAt: DateTime(2026, 10, 9, 10),
);

/// Riwayat dengan isi yang ditentukan test.
class _HistoryRepository extends MockBookingRepository {
  _HistoryRepository(this._items);

  final List<ApiOrder> _items;

  @override
  Future<ApiPage<ApiOrder>> getOrderHistory({
    String? status,
    String? cursor,
    int limit = 20,
  }) async => ApiPage<ApiOrder>(items: _items, hasMore: false, nextCursor: null);
}

Future<void> _pumpActivity(WidgetTester tester, List<ApiOrder> orders) async {
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(_HistoryRepository(orders)),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: ActivityScreen()),
    ),
  );

  // Muat riwayat (tiruan 400 ms) lalu biarkan animasi masuk selesai.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 300));
}

/// Lepas layar supaya animasi/timer yang masih hidup ikut berhenti.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('kartu riwayat masuk berjenjang — maksimal 6 elemen', (tester) async {
    // Layar tinggi supaya seluruh 7 kartu terbangun sekaligus (uji batas 6).
    tester.view.physicalSize = const Size(1080, 8000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final orders = [
      for (var i = 0; i < 7; i++) _order('o$i', OrderStatus.completed),
    ];
    await _pumpActivity(tester, orders);

    // Semua kartu tampil…
    expect(find.textContaining('Connect Motor'), findsNWidgets(7));

    // …tetapi hanya enam yang masuk berjenjang, dengan jeda 30 ms berurutan.
    final entries = tester.widgetList<EnterIn>(find.byType(EnterIn)).toList();
    expect(entries, hasLength(6), reason: 'maks 6 elemen masuk berjenjang');
    expect(entries.first.delay, Duration.zero);
    expect(entries[1].delay, const Duration(milliseconds: 30));
    expect(entries[5].delay, const Duration(milliseconds: 150));

    // Kartu ketujuh tampil langsung tanpa animasi masuk.
    expect(find.textContaining('ORD-o6'), findsOneWidget);

    await _finish(tester);
  });

  testWidgets('badge status terminal memakai check_circle / error_outline', (
    tester,
  ) async {
    final orders = [
      _order('done', OrderStatus.completed),
      _order('cancel', OrderStatus.cancelled),
      _order('live', OrderStatus.tripStarted),
    ];
    await _pumpActivity(tester, orders);

    // Label filter tab juga memuat "Selesai"/"Dibatalkan" — cari di dalam badge saja.
    final badges = find.byType(OrderStatusBadge);
    expect(find.descendant(of: badges, matching: find.text('Selesai')), findsOneWidget);
    expect(
      find.descendant(of: badges, matching: find.text('Dibatalkan')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: badges, matching: find.text('Berlangsung')),
      findsOneWidget,
    );

    // Ikon hanya untuk status terminal — status berjalan cukup warna + teks.
    expect(find.byIcon(AppIcons.success), findsOneWidget);
    expect(find.byIcon(AppIcons.error), findsOneWidget);

    await _finish(tester);
  });

  testWidgets('filter Aktivitas tetap 4 tab', (tester) async {
    await _pumpActivity(tester, [_order('a', OrderStatus.completed)]);

    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(Tab), findsNWidgets(4));

    await _finish(tester);
  });
}
