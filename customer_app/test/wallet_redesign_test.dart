// R3 Dompet (§6 `docs/customer_app_redesign.md`):
// 1. nominal saldo berubah dengan crossfade (`CrossfadeText`) — tidak loncat saat
//    profil disegarkan (push saldo),
// 2. baris memakai ikon uang/riwayat satu varian: `wallet` (isi saldo) dan
//    `receipt_long_outlined` (riwayat) — sama dengan pintasan di beranda,
// 3. detail isi saldo dibuka lewat sheet bawaan M3 (`AppBottomSheet`) — struktur
//    tidak berubah.
//
// Profil di-override supaya test tidak menyentuh jaringan.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/theme/app_icons.dart';
import 'package:connect/core/utils/formatters.dart';
import 'package:connect/core/widgets/crossfade_text.dart';
import 'package:connect/features/home/data/home_data.dart';
import 'package:connect/features/wallet/presentation/wallet_screen.dart';

const _profile = ApiCustomerProfile(
  id: '11111111-1111-4111-8111-111111111111',
  name: 'Ayu Lestari',
  email: 'ayu@example.com',
  phone: '081234567801',
  status: 'active',
  balance: 90000,
);

Future<void> _pumpWallet(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      homeProfileProvider.overrideWith((ref) async => _profile),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: WalletScreen()),
    ),
  );

  // Profil tiruan selesai dibaca + frame pertama.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('saldo Dompet tampil lewat CrossfadeText, bukan Teks biasa', (
    tester,
  ) async {
    await _pumpWallet(tester);

    expect(
      find.descendant(
        of: find.byType(CrossfadeText),
        matching: find.text(formatRupiah(90000)),
      ),
      findsOneWidget,
      reason: 'nominal saldo crossfade saat diperbarui (§5.2)',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('baris Dompet memakai ikon satu varian: wallet & receipt_long_outlined', (
    tester,
  ) async {
    await _pumpWallet(tester);

    final topUpRow = find.ancestor(
      of: find.text('Isi saldo'),
      matching: find.byType(InkWell),
    );
    final historyRow = find.ancestor(
      of: find.text('Riwayat isi saldo'),
      matching: find.byType(InkWell),
    );
    expect(
      find.descendant(of: topUpRow, matching: find.byIcon(AppIcons.wallet)),
      findsOneWidget,
      reason: 'isi saldo memakai AppIcons.wallet (varian outlined)',
    );
    expect(
      find.descendant(of: historyRow, matching: find.byIcon(AppIcons.activity)),
      findsOneWidget,
      reason: 'riwayat memakai receipt_long_outlined — sama dengan beranda',
    );
    expect(find.byIcon(AppIcons.history), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
