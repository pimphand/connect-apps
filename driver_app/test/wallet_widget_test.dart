// Dompet driver diuji sampai ke lapisan widgetnya: satu baris mutasi yang menautkan order
// harus benar-benar bisa dibuka, dan riwayat top up harus menampilkan nominal serta statusnya.
//
// Keduanya adalah bagian yang tidak terlihat dari pengujian model/controller: navigasinya baru
// salah saat disentuh, dan lembar rinciannya baru gagal saat benar-benar dibuka. Repository
// tiruan menggantikan jaringan; tidak ada plugin (Firebase, peramban) yang tersentuh.

import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/network/api_client.dart';
import 'package:connect_driver/core/repositories/driver_repository.dart';
import 'package:connect_driver/features/wallet/presentation/topup_history_screen.dart';
import 'package:connect_driver/features/wallet/presentation/wallet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Repository tiruan untuk layar dompet.
///
/// Hanya tiga panggilan yang dibutuhkan layar dompet dan riwayat top up yang diimplementasikan;
/// sisanya sengaja **melempar** lewat `noSuchMethod` supaya uji ini gagal keras kalau suatu saat
/// ada layar yang tanpa sadar memanggil endpoint lain — bukan diam-diam mengembalikan data
/// kosong yang membuat uji tetap hijau.
class _FakeDriverRepository implements DriverRepository {
  _FakeDriverRepository({this.ledger = const [], this.topUps = const []});

  final List<DriverLedgerEntry> ledger;
  final List<DriverTopUpIntent> topUps;

  @override
  Future<DriverWallet> getWallet() async => const DriverWallet(
    balance: 45000,
    currency: 'IDR',
    minOnlineBalance: 10000,
    topUpAvailable: true,
    minTopUpAmount: 10000,
    maxTopUpAmount: 1000000,
  );

  @override
  Future<ApiPage<DriverLedgerEntry>> listWalletLedger({String? cursor, int limit = 20}) async =>
      ApiPage(items: ledger, hasMore: false, nextCursor: null);

  @override
  Future<ApiPage<DriverTopUpIntent>> listTopUps({String? cursor, int limit = 20}) async =>
      ApiPage(items: topUps, hasMore: false, nextCursor: null);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    '${invocation.memberName} tidak dipakai di uji ini',
  );
}

ProviderContainer _container(_FakeDriverRepository repository) {
  final container = ProviderContainer(
    overrides: [driverRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  return container;
}

/// Satu niat top up yang sudah lunas — bentuk yang paling sering muncul di riwayat.
DriverTopUpIntent _paidIntent({String id = 'intent_1', int amount = 50000}) => DriverTopUpIntent(
  id: id,
  amount: amount,
  status: DriverTopUpStatus.paid,
  provider: 'midtrans',
  paidAt: DateTime.utc(2026, 10, 2, 6, 5),
  createdAt: DateTime.utc(2026, 10, 2, 6),
);

/// Mutasi yang menyebut sebuah order — biaya layanan order tunai.
DriverLedgerEntry _orderEntry({String? refOrderId}) => DriverLedgerEntry(
  id: 'led_1',
  delta: -2000,
  reason: 'platform_fee',
  balanceAfter: 45000,
  refOrderId: refOrderId,
  createdAt: DateTime.utc(2026, 10, 1, 6, 10),
);

void main() {
  group('TopUpHistoryScreen', () {
    testWidgets('menampilkan nominal dan status tiap top up', (tester) async {
      final repository = _FakeDriverRepository(topUps: [_paidIntent()]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(repository),
          child: const MaterialApp(home: TopUpHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rp 50.000'), findsOneWidget);
      expect(find.text('Berhasil'), findsOneWidget);
    });

    testWidgets('menyentuh satu riwayat membuka rinciannya', (tester) async {
      final repository = _FakeDriverRepository(topUps: [_paidIntent()]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(repository),
          child: const MaterialApp(home: TopUpHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Rp 50.000'));
      await tester.pumpAndSettle();

      // Rincian yang tidak ada di baris: nomor referensi, waktu lengkap, dan arti statusnya.
      expect(find.text('Detail top up'), findsOneWidget);
      expect(find.text('Nomor referensi'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.text('Saldo sudah masuk ke dompetmu.'), findsOneWidget);
      // Penyedia pembayaran tidak relevan bagi driver, jadi barisnya tidak ditampilkan.
      expect(find.text('Penyedia pembayaran'), findsNothing);
    });

    testWidgets('riwayat kosong menjelaskan keadaannya', (tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(_FakeDriverRepository()),
          child: const MaterialApp(home: TopUpHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada riwayat top up'), findsOneWidget);
    });
  });

  group('WalletScreen', () {
    Future<void> pumpWallet(WidgetTester tester, _FakeDriverRepository repository) async {
      final router = GoRouter(
        initialLocation: '/wallet',
        routes: [
          GoRoute(path: '/wallet', builder: (context, state) => const WalletScreen()),
          GoRoute(
            path: '/history/:orderId',
            builder: (context, state) =>
                Scaffold(body: Text('DETAIL ${state.pathParameters['orderId']}')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(repository),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('mutasi yang menautkan order membuka detail perjalanannya', (tester) async {
      await pumpWallet(
        tester,
        _FakeDriverRepository(ledger: [_orderEntry(refOrderId: 'ord_1')]),
      );

      expect(find.text('Biaya layanan'), findsOneWidget);

      await tester.tap(find.text('Biaya layanan'));
      await tester.pumpAndSettle();

      expect(find.text('DETAIL ord_1'), findsOneWidget);
    });

    testWidgets('mutasi tanpa order tidak membuka apa pun', (tester) async {
      await pumpWallet(
        tester,
        _FakeDriverRepository(ledger: [_orderEntry()]),
      );

      expect(find.text('Biaya layanan'), findsOneWidget);
      // Tanpa `ref_order_id` tidak ada tanda panah yang menjanjikan layar berikutnya.
      expect(find.byIcon(Icons.chevron_right), findsNothing);

      await tester.tap(find.text('Biaya layanan'));
      await tester.pumpAndSettle();

      expect(find.textContaining('DETAIL '), findsNothing);
    });
  });
}
