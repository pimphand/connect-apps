import 'package:connect_driver/core/models/api_models.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:connect_driver/core/realtime/realtime_service.dart';
import 'package:connect_driver/features/active_order/data/active_order_data.dart';
import 'package:connect_driver/features/history/data/history_data.dart';
import 'package:connect_driver/features/offers/data/offers_data.dart';
import 'package:connect_driver/features/settings/data/settings_data.dart';
import 'package:connect_driver/features/wallet/data/wallet_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pengujian logika yang menentukan perilaku layar tanpa perlu menggambar widget:
/// mesin fase order, leg rute yang dipilih, urutan kartu tawaran, dan preferensi jarak.
///
/// Semuanya adalah fungsi murni yang dihitung dari status server — bagian yang paling mahal
/// kalau salah, karena kesalahannya baru terlihat saat perjalanan sungguhan berjalan.
void main() {
  ApiOrder orderWith(OrderStatus status) => ApiOrder(
    id: 'ord_1',
    code: 'ORD-1',
    status: status,
    serviceType: 'ojek',
    pickup: const ApiLocation(address: 'Jl. Asia Afrika', lat: -6.92, lng: 107.61),
    drop: const ApiLocation(address: 'Jl. Braga', lat: -6.91, lng: 107.60),
  );

  DriverOffer offer({
    required String id,
    int? distanceToPickup,
    DateTime? createdAt,
  }) => DriverOffer(
    id: id,
    code: id.toUpperCase(),
    status: OrderStatus.searchingDriver,
    serviceType: 'ojek',
    pickup: const ApiLocation(address: 'A', lat: -6.9, lng: 107.6),
    drop: const ApiLocation(address: 'B', lat: -6.8, lng: 107.7),
    distanceMeters: 3000,
    total: 15000,
    paymentMethod: 'cash',
    distanceToPickupMeters: distanceToPickup,
    createdAt: createdAt,
  );

  group('routeLegForStatus', () {
    test('sebelum penjemputan memakai leg trip (jemput → tujuan)', () {
      expect(routeLegForStatus(OrderStatus.pending), RouteLeg.trip);
      expect(routeLegForStatus(OrderStatus.searchingDriver), RouteLeg.trip);
    });

    test('selama penjemputan memakai leg pickup (driver → jemput)', () {
      expect(routeLegForStatus(OrderStatus.driverAssigned), RouteLeg.pickup);
      expect(routeLegForStatus(OrderStatus.driverArriving), RouteLeg.pickup);
      expect(routeLegForStatus(OrderStatus.driverArrived), RouteLeg.pickup);
    });

    test('setelah penumpang naik kembali ke leg trip', () {
      expect(routeLegForStatus(OrderStatus.tripStarted), RouteLeg.trip);
      expect(routeLegForStatus(OrderStatus.completed), RouteLeg.trip);
    });
  });

  group('ActiveOrderState.nextAction', () {
    test('mengikuti status dari server, bukan fase di layar', () {
      expect(
        ActiveOrderState(order: orderWith(OrderStatus.driverAssigned)).nextAction,
        OrderAction.arriving,
      );
      // Jalur satu-tombol: dari "menuju" langsung "sudah sampai".
      expect(
        ActiveOrderState(order: orderWith(OrderStatus.driverArriving)).nextAction,
        OrderAction.pickupComplete,
      );
      expect(
        ActiveOrderState(order: orderWith(OrderStatus.driverArrived)).nextAction,
        OrderAction.start,
      );
      expect(
        ActiveOrderState(order: orderWith(OrderStatus.tripStarted)).nextAction,
        OrderAction.complete,
      );
    });

    test('order yang berakhir tidak punya aksi lanjutan', () {
      expect(ActiveOrderState(order: orderWith(OrderStatus.completed)).nextAction, isNull);
      expect(ActiveOrderState(order: orderWith(OrderStatus.cancelled)).nextAction, isNull);
    });

    test('order pra-penugasan belum bisa dijalankan driver', () {
      expect(ActiveOrderState(order: orderWith(OrderStatus.pending)).nextAction, isNull);
    });

    test('label aksi berbahasa Indonesia dan tombol selesai berbeda dari mulai', () {
      expect(OrderAction.arriving.label, 'Saya dalam perjalanan');
      expect(OrderAction.pickupComplete.label, 'Sudah sampai');
      expect(OrderAction.start.label, 'Mulai perjalanan');
      expect(OrderAction.complete.label, 'Selesaikan');
    });
  });

  group('OffersState.sortedByPickupDistance', () {
    test('yang paling dekat ke titik jemput di atas', () {
      final state = OffersState(
        offers: [
          offer(id: 'ord_jauh', distanceToPickup: 3200),
          offer(id: 'ord_dekat', distanceToPickup: 400),
          offer(id: 'ord_tengah', distanceToPickup: 1500),
        ],
      );

      expect(
        state.sortedByPickupDistance.map((item) => item.id),
        ['ord_dekat', 'ord_tengah', 'ord_jauh'],
      );
    });

    test('jarak yang belum diketahui (null) diletakkan paling belakang', () {
      final state = OffersState(
        offers: [
          offer(id: 'ord_kosong'),
          offer(id: 'ord_dekat', distanceToPickup: 400),
        ],
      );

      expect(
        state.sortedByPickupDistance.map((item) => item.id),
        ['ord_dekat', 'ord_kosong'],
      );
    });

    test('urutan stabil menurut waktu dibuat saat jaraknya seri', () {
      final older = DateTime.utc(2026, 9, 30, 10);
      final newer = DateTime.utc(2026, 9, 30, 11);

      final state = OffersState(
        offers: [
          offer(id: 'ord_baru', distanceToPickup: 500, createdAt: newer),
          offer(id: 'ord_lama', distanceToPickup: 500, createdAt: older),
        ],
      );

      expect(
        state.sortedByPickupDistance.map((item) => item.id),
        ['ord_lama', 'ord_baru'],
      );
    });

    test('copyWith bisa menghapus order yang sedang diterima dan notisnya', () {
      const initial = OffersState(acceptingOrderId: 'ord_1', notice: 'pesan');

      final cleared = initial.copyWith(clearAccepting: true, clearNotice: true);

      expect(cleared.acceptingOrderId, isNull);
      expect(cleared.notice, isNull);
      // `null` biasa berarti "jangan diubah", bukan "kosongkan".
      expect(initial.copyWith().notice, 'pesan');
    });

    test('controller disabled tidak memantau apa pun', () {
      final controller = OffersController.disabled();

      expect(controller.state.offers, isEmpty);
      expect(controller.state.isEmpty, isTrue);
    });
  });

  group('offerAcceptOutcome', () {
    test('tawaran yang tidak bisa diambil lagi hilang dari daftar', () {
      for (final code in const [
        'ORDER_TAKEN',
        'ORDER_INVALID_STATUS',
        'NOT_FOUND',
        'ORDER_OUT_OF_RANGE',
      ]) {
        expect(offerAcceptOutcome(code).gone, isTrue, reason: code);
        expect(offerAcceptOutcome(code).notice, isNotNull, reason: code);
      }
    });

    test('di luar radius hilang supaya tombolnya tidak ditekan berulang', () {
      expect(offerAcceptOutcome('ORDER_OUT_OF_RANGE').gone, isTrue);
      expect(offerAcceptOutcome('ORDER_OUT_OF_RANGE').notice, contains('radius'));
    });

    test('posisi belum layak tidak menghilangkan kartu', () {
      // Ordernya masih dalam jangkauan; hanya posisinya yang belum bisa dipakai.
      for (final code in const ['DRIVER_POSITION_UNKNOWN', 'DRIVER_POSITION_STALE']) {
        expect(offerAcceptOutcome(code).gone, isFalse, reason: code);
        expect(offerAcceptOutcome(code).notice, isNotNull, reason: code);
      }
    });

    test('akun belum aktif tidak menghilangkan kartu', () {
      final outcome = offerAcceptOutcome('DRIVER_NOT_ACTIVE');

      expect(outcome.gone, isFalse);
      expect(outcome.notice, isNotNull);
    });

    test('kode asing jatuh ke perilaku lama tanpa notis khusus', () {
      final outcome = offerAcceptOutcome('ENTAH_KODE_BARU');

      expect(outcome.gone, isFalse);
      expect(outcome.notice, isNull);
    });
  });

  group('HistoryFilterX', () {
    test('memetakan filter ke parameter status endpoint', () {
      expect(HistoryFilter.all.status, isNull);
      expect(HistoryFilter.completed.status, OrderStatus.completed);
      expect(HistoryFilter.cancelled.status, OrderStatus.cancelled);
    });

    test('label chip berbahasa Indonesia', () {
      expect(HistoryFilter.values.map((filter) => filter.label), [
        'Semua',
        'Selesai',
        'Dibatalkan',
      ]);
    });
  });

  group('formatDistanceIn', () {
    test('kilometer memakai bentuk standar aplikasi', () {
      expect(formatDistanceIn(DistanceUnit.kilometers, 820), '820 m');
      expect(formatDistanceIn(DistanceUnit.kilometers, 4200), '4,2 km');
    });

    test('mil dikonversi di tepi tampilan', () {
      // 1.609,344 m = tepat 1 mil.
      expect(formatDistanceIn(DistanceUnit.miles, 1609), '1,0 mi');
      // Di bawah 0,1 mil, kaki lebih terbaca daripada angka "0,0 mi".
      expect(formatDistanceIn(DistanceUnit.miles, 90), '295 kaki');
    });

    test('nilai wire preferensi dibaca bolak-balik', () {
      expect(distanceUnitFromWire('mi'), DistanceUnit.miles);
      expect(distanceUnitFromWire(null), DistanceUnit.kilometers);
      expect(DistanceUnit.miles.wire, 'mi');
    });
  });

  group('dompet: parsing angka', () {
    test('menerima bentuk kiriman server yang berbeda-beda', () {
      // JSON tidak punya tipe integer sendiri: `bigint` bisa sampai sebagai string.
      expect(parseIntValue(45000), 45000);
      expect(parseIntValue(45000.0), 45000);
      expect(parseIntValue('45000'), 45000);
      expect(parseIntValue('-2000'), -2000);
    });

    test('nilai tak terbaca jatuh ke fallback, bukan melempar', () {
      expect(parseIntValue(null), 0);
      expect(parseIntValue('bukan angka'), 0);
      expect(parseIntValue(null, fallback: 10000), 10000);
    });
  });

  group('dompet: label mutasi', () {
    test('alasan yang dikenal punya nama Indonesia', () {
      expect(driverLedgerReasonLabel('trip_earning'), 'Penghasilan perjalanan');
      expect(driverLedgerReasonLabel('platform_fee'), 'Biaya layanan');
      expect(driverLedgerReasonLabel('topup'), 'Top up saldo');
      expect(driverLedgerReasonLabel('adjustment'), 'Penyesuaian');
    });

    test('alasan asing tidak ditampilkan mentah', () {
      expect(driverLedgerReasonLabel('sesuatu_yang_baru'), 'Mutasi saldo');
    });
  });

  group('dompet: DriverWallet', () {
    test('membaca saldo + aturan top up dari server', () {
      final wallet = DriverWallet.fromJson({
        'balance': '45000',
        'currency': 'IDR',
        'topup': {'available': true, 'min_amount': 10000, 'max_amount': 1000000},
      });

      expect(wallet.balance, 45000);
      expect(wallet.topUpAvailable, isTrue);
      expect(wallet.minTopUpAmount, 10000);
      expect(wallet.maxTopUpAmount, 1000000);
    });

    test('tanpa blok topup tombolnya mati dan batasnya memakai bawaannya', () {
      // Gateway belum dikonfigurasi di server: `available` tidak ada, jadi `false`.
      final wallet = DriverWallet.fromJson({'balance': 0, 'currency': 'IDR'});

      expect(wallet.topUpAvailable, isFalse);
      expect(wallet.minTopUpAmount, 10000);
      expect(wallet.maxTopUpAmount, 1000000);
    });
  });

  group('dompet: DriverTopUpStatus', () {
    test('memetakan status wire', () {
      expect(DriverTopUpStatus.fromWire('paid'), DriverTopUpStatus.paid);
      expect(DriverTopUpStatus.fromWire('expired'), DriverTopUpStatus.expired);
      expect(DriverTopUpStatus.fromWire('failed'), DriverTopUpStatus.failed);
      expect(DriverTopUpStatus.fromWire('pending'), DriverTopUpStatus.pending);
    });

    test('status asing atau kosong dianggap masih menunggu', () {
      expect(DriverTopUpStatus.fromWire(null), DriverTopUpStatus.pending);
      expect(DriverTopUpStatus.fromWire('entah'), DriverTopUpStatus.pending);
    });

    test('hanya paid yang dianggap lunas, hanya pending yang menunggu', () {
      expect(DriverTopUpStatus.paid.isPaid, isTrue);
      expect(DriverTopUpStatus.expired.isPaid, isFalse);
      expect(DriverTopUpStatus.failed.isPaid, isFalse);
      expect(DriverTopUpStatus.pending.isPending, isTrue);
    });
  });

  group('dompet: DriverTopUpIntent', () {
    test('halaman pembayaran hanya berarti selama menunggu pembayaran', () {
      final pending = DriverTopUpIntent(
        id: 'intent_1',
        amount: 50000,
        status: DriverTopUpStatus.pending,
        provider: 'midtrans',
        paymentUrl: 'https://app.sandbox.midtrans.com/snap/v4/redirection/abc',
      );

      expect(pending.hasPaymentPage, isTrue);

      // Sudah dibatalkan: URL-nya mungkin masih tersimpan, tapi tidak boleh ditawarkan lagi.
      expect(
        DriverTopUpIntent(
          id: 'intent_1',
          amount: 50000,
          status: DriverTopUpStatus.expired,
          provider: 'midtrans',
          paymentUrl: pending.paymentUrl,
        ).hasPaymentPage,
        isFalse,
      );
    });

    test('tanpa URL tidak ada halaman yang bisa dibuka', () {
      final intent = DriverTopUpIntent.fromJson({
        'id': 'intent_1',
        'amount': 50000,
        'status': 'pending',
        'provider': 'midtrans',
        'payment_url': null,
      });

      expect(intent.hasPaymentPage, isFalse);
    });

    test('membaca niat yang sudah lunas', () {
      final intent = DriverTopUpIntent.fromJson({
        'id': 'intent_1',
        'amount': '50000',
        'status': 'paid',
        'provider': 'midtrans',
        'paid_at': '2026-09-30T06:05:00.000Z',
      });

      expect(intent.amount, 50000);
      expect(intent.status.isPaid, isTrue);
      expect(intent.paidAt, DateTime.utc(2026, 9, 30, 6, 5));
    });
  });

  group('kanal feed driver', () {
    test('driver.offline membawa saldo dan batasnya untuk dijelaskan ke driver', () {
      final event = parseDriverFeedEvent({
        'type': 'driver.offline',
        'reason': 'BALANCE_BELOW_MINIMUM',
        'balance': 6500,
        'min_balance': 10000,
        'at': '2026-10-01T00:00:00.000Z',
      });

      expect(event, isA<ForcedOfflineEvent>());
      final offline = event! as ForcedOfflineEvent;
      expect(offline.balance, 6500);
      expect(offline.minBalance, 10000);
    });

    test('tipe yang tidak dikenal diabaikan, bukan dianggap error', () {
      expect(parseDriverFeedEvent({'type': 'entah.apa'}), isNull);
    });
  });

  group('dompet: WalletState', () {
    test('tanpa dompet yang terbaca saldo nol dan top up mati', () {
      const state = WalletState();

      expect(state.balance, 0);
      expect(state.canTopUp, isFalse);
      expect(state.entries, isEmpty);
      expect(state.loading, isTrue);
    });

    test('copyWith tidak menghapus dompet yang sudah terbaca', () {
      const wallet = DriverWallet(
        balance: 45000,
        currency: 'IDR',
        minOnlineBalance: 10000,
        topUpAvailable: true,
        minTopUpAmount: 10000,
        maxTopUpAmount: 1000000,
      );

      final loaded = const WalletState().copyWith(wallet: wallet, loading: false);
      final next = loaded.copyWith(entries: const []);

      expect(next.balance, 45000);
      expect(next.canTopUp, isTrue);
    });

    test('saldo di bawah batas Online ditandai butuh top up dulu', () {
      const wallet = DriverWallet(
        balance: 9500,
        currency: 'IDR',
        minOnlineBalance: 10000,
        topUpAvailable: true,
        minTopUpAmount: 10000,
        maxTopUpAmount: 1000000,
      );

      expect(wallet.belowOnlineMinimum, isTrue);
      expect(wallet.balance, 9500);
    });

    test('saldo pas di batas sudah boleh Online', () {
      const wallet = DriverWallet(
        balance: 10000,
        currency: 'IDR',
        minOnlineBalance: 10000,
        topUpAvailable: true,
        minTopUpAmount: 10000,
        maxTopUpAmount: 1000000,
      );

      expect(wallet.belowOnlineMinimum, isFalse);
    });
  });

  group('dompet: TopUpState', () {
    test('lunas hanya saat niatnya berstatus paid', () {
      const empty = TopUpState();
      expect(empty.isPaid, isFalse);
      expect(empty.awaitingPayment, isFalse);

      final pending = TopUpState(
        intent: DriverTopUpIntent(
          id: 'intent_1',
          amount: 50000,
          status: DriverTopUpStatus.pending,
          provider: 'midtrans',
          paymentUrl: 'https://example.test/pay',
        ),
      );

      expect(pending.isPaid, isFalse);
      expect(pending.awaitingPayment, isTrue);
    });

    test('copyWith bisa membersihkan pesan sekali-tampil', () {
      const initial = TopUpState(notice: 'Pembayaran belum masuk');

      expect(initial.copyWith(clearNotice: true).notice, isNull);
      // `null` biasa berarti "jangan diubah", bukan "kosongkan".
      expect(initial.copyWith().notice, 'Pembayaran belum masuk');
    });
  });

  group('dompet: TopUpHistoryState', () {
    test('tanpa riwayat yang terbaca: kosong dan masih memuat', () {
      const state = TopUpHistoryState();

      expect(state.items, isEmpty);
      expect(state.loading, isTrue);
      expect(state.hasMore, isFalse);
    });

    test('copyWith mempertahankan daftar saat hanya penanda memuat yang berubah', () {
      final intent = DriverTopUpIntent(
        id: 'intent_1',
        amount: 50000,
        status: DriverTopUpStatus.paid,
        provider: 'midtrans',
      );

      final loaded = const TopUpHistoryState().copyWith(items: [intent], loading: false);
      final older = loaded.copyWith(loadingOlder: true);

      expect(older.items, hasLength(1));
      expect(older.loadingOlder, isTrue);
      expect(older.loading, isFalse);
    });
  });
}
