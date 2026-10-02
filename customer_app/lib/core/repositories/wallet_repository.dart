import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import '../data/mock_wallet_repository.dart';
import '../models/customer_wallet_models.dart';
import '../network/api_client.dart';

/// Akses dompet penumpang: saldo dan alur isi saldo (`/api/v1/wallet`).
///
/// Endpointnya **terpisah** dari `/api/v1/me` yang dipakai beranda: `me` membawa saldo
/// sebagai potret profil, sedangkan di sini yang dibaca adalah dompetnya langsung beserta
/// aturan top up yang berlaku. Pemisahan ini mengikuti kontrak server, bukan preferensi.
abstract class WalletRepository {
  /// Saldo + aturan isi saldo (`GET /api/v1/wallet`).
  Future<CustomerWallet> getWallet();

  /// Membuat niat isi saldo (`POST /api/v1/wallet/topup`) — saldo **belum** bertambah sampai
  /// gateway mengabarkan pembayarannya diterima.
  Future<CustomerTopUpIntent> createTopUp(int amount);

  /// Status satu niat isi saldo (`GET /api/v1/wallet/topup/{id}`).
  ///
  /// Dipanggil sebagai reaksi atas tindakan pengguna (kembali dari halaman pembayaran, atau
  /// menekan "Saya sudah bayar") — bukan berkala.
  Future<CustomerTopUpIntent> getTopUp(String id);

  /// Tagihan isi saldo yang masih menunggu pembayaran, atau `null` kalau tidak ada
  /// (`GET /api/v1/wallet/topup/active`).
  ///
  /// Dibaca sekali saat layar isi saldo dibuka: kalau ternyata masih ada tagihan yang belum
  /// selesai, yang ditampilkan adalah tagihan itu — bukan formulir nominal yang akan ditolak
  /// server.
  Future<CustomerTopUpIntent?> getActiveTopUp();

  /// Riwayat isi saldo milik pengguna, terbaru dulu (`GET /api/v1/wallet/topups`).
  Future<ApiPage<CustomerTopUpIntent>> listTopUps({String? cursor, int limit = 20});

  /// Mutasi saldo milik pengguna, terbaru dulu (`GET /api/v1/wallet/ledger`).
  ///
  /// Berbeda dari [listTopUps] yang hanya berisi niat isi saldo: di sini setiap perubahan
  /// saldo ikut, termasuk pembayaran perjalanan dan pengembalian dana. Pertanyaannya berbeda
  /// — "kok saldo saya berubah?" versus "isi saldo saya yang mana yang masuk?".
  Future<ApiPage<CustomerWalletEntry>> listLedger({String? cursor, int limit = 20});
}

class HttpWalletRepository implements WalletRepository {
  HttpWalletRepository(this._client);

  final ApiClient _client;

  @override
  Future<CustomerWallet> getWallet() async {
    final json = await _client.getJson('/api/v1/wallet');
    return CustomerWallet.fromJson(json);
  }

  @override
  Future<CustomerTopUpIntent> createTopUp(int amount) async {
    final json = await _client.postJson(
      '/api/v1/wallet/topup',
      body: {'amount': amount},
    );

    return CustomerTopUpIntent.fromJson(json);
  }

  @override
  Future<CustomerTopUpIntent> getTopUp(String id) async {
    final json = await _client.getJson('/api/v1/wallet/topup/$id');
    return CustomerTopUpIntent.fromJson(json);
  }

  @override
  Future<CustomerTopUpIntent?> getActiveTopUp() async {
    final json = await _client.getJson('/api/v1/wallet/topup/active');
    final intent = json['intent'];

    // `null` adalah jawaban yang sah di sini — artinya tidak ada yang menunggu.
    return intent is Map
        ? CustomerTopUpIntent.fromJson(Map<String, dynamic>.from(intent))
        : null;
  }

  @override
  Future<ApiPage<CustomerTopUpIntent>> listTopUps({String? cursor, int limit = 20}) {
    return _client.getPage<CustomerTopUpIntent>(
      '/api/v1/wallet/topups',
      query: {'cursor': ?cursor, 'limit': limit},
      parse: CustomerTopUpIntent.fromJson,
    );
  }

  @override
  Future<ApiPage<CustomerWalletEntry>> listLedger({String? cursor, int limit = 20}) {
    return _client.getPage<CustomerWalletEntry>(
      '/api/v1/wallet/ledger',
      query: {'cursor': ?cursor, 'limit': limit},
      parse: CustomerWalletEntry.fromJson,
    );
  }
}

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  if (AppConfig.useMockRepository) return MockWalletRepository();
  return HttpWalletRepository(ref.watch(apiClientProvider));
});
