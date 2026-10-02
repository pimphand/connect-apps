// Isi saldo penumpang bertumpu pada dua hal: aturan yang dibaca dari server (bukan disalin
// di klien) dan satu klaim status niat yang tidak boleh menambah saldo dua kali. Model,
// controller, dan layarnya diperiksa di sini.

import 'package:connect/core/models/customer_wallet_models.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/network/api_exception.dart';
import 'package:connect/core/repositories/wallet_repository.dart';
import 'package:connect/features/wallet/data/wallet_data.dart';
import 'package:connect/features/wallet/presentation/topup_history_screen.dart';
import 'package:connect/features/wallet/presentation/topup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Dompet tiruan yang mengikuti aturan server seperlunya: niat `pending`, lalu `paid` saat
/// diperiksa. Tidak membuat halaman pembayaran (`paymentUrl` null) supaya layar tidak
/// mencoba membuka peramban di lingkungan pengujian.
class _FakeWalletRepository implements WalletRepository {
  int balance = 90000;
  int createCalls = 0;
  int getTopUpCalls = 0;
  int? lastAmount;

  /// Tagihan yang dianggap masih berjalan di server; `null` = tidak ada.
  CustomerTopUpIntent? activeIntent;

  /// `true` menirukan penolakan server untuk tagihan kedua.
  bool rejectCreate = false;

  final _intents = <String, CustomerTopUpIntent>{};

  /// Mutasi saldo yang dikembalikan `listLedger`.
  final ledgerEntries = <CustomerWalletEntry>[];

  @override
  Future<CustomerTopUpIntent?> getActiveTopUp() async => activeIntent;

  @override
  Future<CustomerWallet> getWallet() async => CustomerWallet(
    balance: balance,
    currency: 'IDR',
    topUpAvailable: true,
    minTopUpAmount: 10000,
    maxTopUpAmount: 1000000,
  );

  @override
  Future<CustomerTopUpIntent> createTopUp(int amount) async {
    createCalls++;
    lastAmount = amount;

    final active = activeIntent;
    if (rejectCreate && active != null) {
      throw ApiException(
        message: 'Masih ada isi saldo yang menunggu pembayaran.',
        code: 'TOPUP_ALREADY_PENDING',
        statusCode: 422,
        details: {'intent': _intentJson(active)},
      );
    }

    final intent = CustomerTopUpIntent(
      id: 'int-$createCalls',
      amount: amount,
      status: CustomerTopUpStatus.pending,
      provider: 'midtrans',
      createdAt: DateTime.utc(2026, 10, 2),
    );
    _intents[intent.id] = intent;
    return intent;
  }

  @override
  Future<CustomerTopUpIntent> getTopUp(String id) async {
    getTopUpCalls++;

    final intent = _intents[id]!;
    if (!intent.status.isPending) return intent;

    balance += intent.amount;
    final paid = CustomerTopUpIntent(
      id: intent.id,
      amount: intent.amount,
      status: CustomerTopUpStatus.paid,
      provider: intent.provider,
      paidAt: DateTime.utc(2026, 10, 2),
      createdAt: intent.createdAt,
    );
    _intents[id] = paid;
    return paid;
  }

  @override
  Future<ApiPage<CustomerTopUpIntent>> listTopUps({String? cursor, int limit = 20}) async {
    final items = _intents.values.toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));

    return ApiPage(items: items, hasMore: false, nextCursor: null);
  }

  @override
  Future<ApiPage<CustomerWalletEntry>> listLedger({String? cursor, int limit = 20}) async {
    final items = [...ledgerEntries]
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));

    return ApiPage(items: items, hasMore: false, nextCursor: null);
  }
}

/// Bentuk wire satu niat top up — dipakai untuk membawa tagihan yang sudah ada di dalam
/// `details` penolakan, seperti server.
Map<String, dynamic> _intentJson(CustomerTopUpIntent intent) => {
  'id': intent.id,
  'amount': intent.amount,
  'status': intent.status.wire,
  'provider': intent.provider,
  'payment_url': intent.paymentUrl,
  'expires_at': intent.expiresAt?.toIso8601String(),
  'paid_at': intent.paidAt?.toIso8601String(),
  'created_at': intent.createdAt?.toIso8601String(),
};

/// Tagihan yang masih menunggu pembayaran, lengkap dengan halaman gatewaynya.
CustomerTopUpIntent _pendingIntent({String id = 'int-active', int amount = 75000}) =>
    CustomerTopUpIntent(
      id: id,
      amount: amount,
      status: CustomerTopUpStatus.pending,
      provider: 'midtrans',
      paymentUrl: 'https://example.test/pay',
      createdAt: DateTime.utc(2026, 10, 2),
    );

ProviderContainer _container(_FakeWalletRepository repository) {
  final container = ProviderContainer(
    overrides: [walletRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('CustomerWallet', () {
    test('membaca aturan top up yang bersarang di field topup', () {
      final wallet = CustomerWallet.fromJson(const {
        'balance': '25000',
        'currency': 'IDR',
        'topup': {'available': true, 'min_amount': 10000, 'max_amount': 500000},
      });

      expect(wallet.balance, 25000);
      expect(wallet.topUpAvailable, isTrue);
      expect(wallet.minTopUpAmount, 10000);
      expect(wallet.maxTopUpAmount, 500000);
    });

    test('field topup yang hilang memakai nilai aman dan gateway mati', () {
      final wallet = CustomerWallet.fromJson(const {'balance': 0});

      expect(wallet.topUpAvailable, isFalse);
      expect(wallet.minTopUpAmount, 10000);
      expect(wallet.maxTopUpAmount, 1000000);
    });
  });

  group('CustomerTopUpStatus', () {
    test('status yang tidak dikenal jatuh ke pending', () {
      expect(CustomerTopUpStatus.fromWire('entah'), CustomerTopUpStatus.pending);
      expect(CustomerTopUpStatus.fromWire('paid').isPaid, isTrue);
    });

    test('halaman pembayaran hanya berarti selama masih menunggu', () {
      const paid = CustomerTopUpIntent(
        id: 'a',
        amount: 50000,
        status: CustomerTopUpStatus.paid,
        provider: 'midtrans',
        paymentUrl: 'https://example.test/pay',
      );

      expect(paid.hasPaymentPage, isFalse);
    });
  });

  group('TopUpController', () {
    test('submit mengajukan nominal dan belum menambah saldo', () async {
      final repository = _FakeWalletRepository();
      final container = _container(repository);
      final controller = container.read(topUpProvider.notifier);

      final ready = await controller.submit(50000);

      // Tanpa halaman pembayaran (mock), submit tidak minta peramban dibuka.
      expect(ready, isFalse);
      expect(repository.lastAmount, 50000);
      expect(container.read(topUpProvider).intent?.amount, 50000);
    });

    test('check memindahkan niat ke paid dan menambah saldo sekali', () async {
      final repository = _FakeWalletRepository();
      final container = _container(repository);
      final controller = container.read(topUpProvider.notifier);

      await controller.submit(50000);
      await controller.check();

      expect(container.read(topUpProvider).isPaid, isTrue);

      // Pemeriksaan kedua tidak boleh menambah saldo lagi.
      await controller.check();
      expect(repository.balance, 140000);
      expect(repository.getTopUpCalls, 1);
    });

    test('reset membuka niat baru', () async {
      final repository = _FakeWalletRepository();
      final container = _container(repository);
      final controller = container.read(topUpProvider.notifier);

      await controller.submit(50000);
      controller.reset();

      expect(container.read(topUpProvider).intent, isNull);
    });

    test('loadActive memuat tagihan yang masih menunggu', () async {
      final repository = _FakeWalletRepository()..activeIntent = _pendingIntent();
      final container = _container(repository);
      final controller = container.read(topUpProvider.notifier);

      await controller.loadActive();

      final state = container.read(topUpProvider);
      expect(state.intent?.id, 'int-active');
      expect(state.awaitingPayment, isTrue);
    });

    test('submit yang ditolak memuat tagihan yang ada, bukan pesan galat', () async {
      final repository = _FakeWalletRepository()
        ..activeIntent = _pendingIntent()
        ..rejectCreate = true;
      final container = _container(repository);
      final controller = container.read(topUpProvider.notifier);

      final ready = await controller.submit(50000);
      final state = container.read(topUpProvider);

      expect(ready, isFalse);
      // Tagihan yang sudah ada yang ditampilkan; tidak ada galat yang menyuruh mengulang.
      expect(state.intent?.id, 'int-active');
      expect(state.errorMessage, isNull);
      expect(state.notice, isNotNull);
    });
  });

  group('TopUpHistory', () {
    test('memuat niat isi saldo yang sudah selesai', () async {
      final repository = _FakeWalletRepository();
      final container = _container(repository);

      // Satu top up diselesaikan lewat jalur yang sama dengan layar.
      final topUp = container.read(topUpProvider.notifier);
      await topUp.submit(50000);
      await topUp.check();

      await container.read(topUpHistoryProvider.notifier).refresh();
      final state = container.read(topUpHistoryProvider);

      expect(state.items, hasLength(1));
      expect(state.items.single.amount, 50000);
      expect(state.items.single.status, CustomerTopUpStatus.paid);
    });

    testWidgets('layar riwayat menampilkan nominal dan statusnya', (tester) async {
      final repository = _FakeWalletRepository();
      final created = await repository.createTopUp(50000);
      await repository.getTopUp(created.id);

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
      final repository = _FakeWalletRepository();
      final created = await repository.createTopUp(50000);
      await repository.getTopUp(created.id);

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
      expect(find.text('Detail isi saldo'), findsOneWidget);
      expect(find.text('Nomor referensi'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.text('Saldo sudah masuk ke ConnectPay-mu.'), findsOneWidget);
      // Penyedia pembayaran tidak relevan bagi penumpang, jadi barisnya tidak ditampilkan.
      expect(find.text('Penyedia pembayaran'), findsNothing);
    });

    testWidgets('tab Mutasi menampilkan perubahan saldo beserta arahnya', (tester) async {
      final repository = _FakeWalletRepository()
        ..ledgerEntries.add(
          CustomerWalletEntry(
            id: 'led-1',
            delta: -20000,
            reason: 'order_payment',
            balanceAfter: 70000,
            createdAt: DateTime.utc(2026, 10, 2, 7, 5),
          ),
        );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(repository),
          child: const MaterialApp(home: TopUpHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mutasi'));
      await tester.pumpAndSettle();

      // Alasan dibaca sebagai kalimat, bukan kode, dan arahnya terlihat dari tanda minusnya.
      expect(find.text('Pembayaran perjalanan'), findsOneWidget);
      expect(find.text('-Rp 20.000'), findsOneWidget);
    });

    testWidgets('mutasi yang menautkan order membuka detail pesanannya', (tester) async {
      final repository = _FakeWalletRepository()
        ..ledgerEntries.add(
          CustomerWalletEntry(
            id: 'led-2',
            delta: -20000,
            reason: 'order_payment',
            balanceAfter: 70000,
            refOrderId: 'order-9',
            createdAt: DateTime.utc(2026, 10, 2, 7, 5),
          ),
        );

      final router = GoRouter(
        initialLocation: '/topup/history',
        routes: [
          GoRoute(path: '/topup/history', builder: (_, _) => const TopUpHistoryScreen()),
          GoRoute(
            path: '/activity/:id',
            builder: (_, state) =>
                Scaffold(body: Text('PESANAN ${state.pathParameters['id']}')),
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

      await tester.tap(find.text('Mutasi'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pembayaran perjalanan'));
      await tester.pumpAndSettle();

      // Mutasi menyebut perjalanan mana; nomor order mentah tidak berguna bagi penumpang.
      expect(find.text('PESANAN order-9'), findsOneWidget);
    });
  });

  group('TopUpScreen', () {
    Future<void> pump(WidgetTester tester, _FakeWalletRepository repository) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(repository),
          child: const MaterialApp(home: TopUpScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('memilih nominal lalu mengajukan tagihan', (tester) async {
      final repository = _FakeWalletRepository();
      await pump(tester, repository);

      await tester.tap(find.text('Rp 50.000').first);
      await tester.pump();
      await tester.tap(find.text('Lanjut bayar'));
      await tester.pumpAndSettle();

      expect(repository.lastAmount, 50000);
      // Judul state dan label badge sama-sama "Menunggu pembayaran"; tombolnya yang khas.
      expect(find.text('Saya sudah bayar'), findsOneWidget);
    });

    testWidgets('menandai sudah bayar menampilkan keberhasilan', (tester) async {
      final repository = _FakeWalletRepository();
      await pump(tester, repository);

      await tester.tap(find.text('Rp 50.000').first);
      await tester.pump();
      await tester.tap(find.text('Lanjut bayar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Saya sudah bayar'));
      await tester.pumpAndSettle();

      expect(find.text('Isi saldo berhasil'), findsOneWidget);
      expect(find.text('Saldo sekarang'), findsOneWidget);
    });

    testWidgets('dibuka saat masih menunggu: tampilkan tagihan, bukan formulir nominal', (
      tester,
    ) async {
      final repository = _FakeWalletRepository()..activeIntent = _pendingIntent();
      await pump(tester, repository);

      expect(find.text('Buka halaman pembayaran'), findsOneWidget);
      expect(find.text('Saya sudah bayar'), findsOneWidget);
      // Formulir nominal tidak ditawarkan selama tagihan lama belum selesai.
      expect(find.text('Lanjut bayar'), findsNothing);
    });
  });
}
