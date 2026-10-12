// Detail order customer hanya menampilkan **total** pembayaran — rincian harga
// (tarif/diskon/voucher) disembunyikan (permintaan 9 Okt 2026; cakupan
// "detail order + booking" — bagian bookingnya diuji di `booking_redesign_test`).
//
// Repository di-override supaya test tidak menyentuh jaringan.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/core/utils/formatters.dart';
import 'package:connect/features/activity/presentation/order_detail_screen.dart';

Future<void> _pumpDetail(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: OrderDetailScreen(orderId: 'order-1')),
    ),
  );

  // Detail order (250 ms) + geometri rute tiruan (200 ms) selesai dibaca.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('detail order: hanya total pembayaran — rincian tarif disembunyikan', (
    tester,
  ) async {
    await _pumpDetail(tester);

    expect(find.text('Pembayaran'), findsOneWidget);

    // Total order tiruan (Rp 12.500) tetap tampil…
    expect(find.text(formatRupiah(12500)), findsOneWidget);

    // …tetapi baris rincian tarif tidak.
    expect(find.text('Tarif'), findsNothing);
    expect(find.text('Diskon'), findsNothing);
    expect(find.text(formatRupiah(11000)), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
