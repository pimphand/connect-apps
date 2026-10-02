import '../models/customer_wallet_models.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../repositories/wallet_repository.dart';

/// Dompet tiruan untuk `--dart-define=USE_MOCK_REPOSITORY=true`.
///
/// Bukan untuk produksi, dan sengaja **tidak** membuat halaman pembayaran: di mode ini tidak
/// ada gateway sungguhan, jadi `createTopUp` mengembalikan niat `pending` tanpa URL dan
/// [getTopUp] langsung melunasinya sambil menambah saldo. Dengan begitu ketiga langkah layar
/// isi saldo (pilih nominal → menunggu → berhasil) tetap bisa dicoba tanpa backend.
class MockWalletRepository implements WalletRepository {
  int _balance = 90000;

  /// Niat yang sudah diajukan di mode ini, berurut berdasarkan id.
  final _intents = <String, CustomerTopUpIntent>{};

  /// Mutasi saldo tiruan. Diisi satu baris awal supaya tab "Mutasi" tidak kosong saat mode
  /// mock dibuka pertama kali; setiap top up yang lunas menambah satu baris lagi.
  final _ledger = <CustomerWalletEntry>[
    CustomerWalletEntry(
      id: 'mock-ledger-1',
      delta: 90000,
      reason: 'topup',
      balanceAfter: 90000,
      createdAt: DateTime.now().toUtc(),
    ),
  ];

  @override
  Future<CustomerWallet> getWallet() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));

    return CustomerWallet(
      balance: _balance,
      currency: 'IDR',
      topUpAvailable: true,
      minTopUpAmount: 10000,
      maxTopUpAmount: 1000000,
    );
  }

  @override
  Future<CustomerTopUpIntent> createTopUp(int amount) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final id = 'mock-topup-${_intents.length + 1}';
    final intent = CustomerTopUpIntent(
      id: id,
      amount: amount,
      status: CustomerTopUpStatus.pending,
      provider: 'midtrans',
      createdAt: DateTime.now().toUtc(),
    );

    _intents[id] = intent;
    return intent;
  }

  @override
  Future<CustomerTopUpIntent> getTopUp(String id) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final intent = _intents[id];
    if (intent == null) {
      throw const ApiException(message: 'Top up tidak ditemukan', code: 'NOT_FOUND');
    }

    // Pemeriksaan pertama dianggap pembayaran yang sudah masuk: mock tidak punya gateway
    // untuk mengabarkannya, jadi keputusan ada di sisi klien.
    if (intent.status.isPending) {
      _balance += intent.amount;
      final paid = CustomerTopUpIntent(
        id: intent.id,
        amount: intent.amount,
        status: CustomerTopUpStatus.paid,
        provider: intent.provider,
        paidAt: DateTime.now().toUtc(),
        createdAt: intent.createdAt,
      );
      _intents[id] = paid;

      _ledger.insert(
        0,
        CustomerWalletEntry(
          id: 'mock-ledger-${_ledger.length + 1}',
          delta: intent.amount,
          reason: 'topup',
          balanceAfter: _balance,
          createdAt: paid.paidAt ?? DateTime.now().toUtc(),
        ),
      );

      return paid;
    }

    return intent;
  }

  @override
  Future<CustomerTopUpIntent?> getActiveTopUp() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));

    // Yang paling baru lebih dulu, sama seperti server: satu tagihan berjalan per pengguna,
    // jadi yang pertama ditemukan memang yang seharusnya ditampilkan.
    final pending = _intents.values.where((intent) => intent.status.isPending).toList()
      ..sort(
        (a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
      );

    return pending.isEmpty ? null : pending.first;
  }

  @override
  Future<ApiPage<CustomerTopUpIntent>> listTopUps({String? cursor, int limit = 20}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final items = _intents.values.toList()
      ..sort(
        (a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
      );

    // Mock tidak menyimpan lebih dari beberapa baris, jadi satu halaman selalu cukup.
    return ApiPage(
      items: items.take(limit).toList(growable: false),
      hasMore: false,
      nextCursor: null,
    );
  }

  @override
  Future<ApiPage<CustomerWalletEntry>> listLedger({String? cursor, int limit = 20}) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final items = [..._ledger]
      ..sort(
        (a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
      );

    return ApiPage(
      items: items.take(limit).toList(growable: false),
      hasMore: false,
      nextCursor: null,
    );
  }
}
