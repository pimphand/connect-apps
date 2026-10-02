/// Model dompet penumpang (saldo ConnectPay + top up).
///
/// Ditulis tangan — bukan `freezed` seperti DTO lain di `api_models.dart` — dengan alasan
/// yang sama dengan `DriverWallet` di `driver_app`: aturan top up datang **bersarang** di
/// dalam field `topup`, sehingga pemetaannya lebih jujur ditulis apa adanya daripada
/// dipaksakan lewat `@JsonKey`. Sama seperti model driver, semuanya **toleran**: field yang
/// hilang atau bentuk yang tak terduga memakai nilai aman, bukan melempar — satu layar saldo
/// tidak boleh gagal terbuka hanya karena satu field baru di server.
library;

/// Angka yang toleran terhadap bentuk kiriman server (`20000`, `20000.0`, `"20000"`).
///
/// Uang di server selalu integer rupiah, tetapi JSON tidak punya tipe integer sendiri —
/// kolom `bigint` bisa sampai sebagai string di sebagian jalur. Nilai yang tidak terbaca
/// jatuh ke [fallback], bukan melempar.
int parseIntValue(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

/// Tanggal ISO 8601 → `DateTime`, `null` kalau tidak bisa dibaca.
DateTime? parseIsoDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

/// Saldo dompet penumpang (`GET /api/v1/wallet`).
///
/// Aturan top up ikut dibawa server (`min_amount`, `max_amount`, `available`) alih-alih
/// disalin di aplikasi: satu angka yang berubah di server tidak boleh membuat formulir di
/// sini memvalidasi aturan yang sudah tidak berlaku.
class CustomerWallet {
  const CustomerWallet({
    required this.balance,
    required this.currency,
    required this.topUpAvailable,
    required this.minTopUpAmount,
    required this.maxTopUpAmount,
  });

  final int balance;
  final String currency;

  /// `false` = gateway pembayaran belum dikonfigurasi di server; tombol isi saldo harus mati.
  final bool topUpAvailable;
  final int minTopUpAmount;
  final int maxTopUpAmount;

  factory CustomerWallet.fromJson(Map<String, dynamic> json) {
    final topup = json['topup'] is Map
        ? Map<String, dynamic>.from(json['topup'] as Map)
        : const <String, dynamic>{};

    return CustomerWallet(
      balance: parseIntValue(json['balance']),
      currency: '${json['currency'] ?? 'IDR'}',
      topUpAvailable: topup['available'] == true,
      minTopUpAmount: parseIntValue(topup['min_amount'], fallback: 10_000),
      maxTopUpAmount: parseIntValue(topup['max_amount'], fallback: 1_000_000),
    );
  }
}

/// Status satu niat top up. Tidak ada jalan kembali ke [pending] setelah diputuskan.
///
/// Bentuknya seperti enum, tetapi ditulis sebagai kelas dengan [wire] dan [label] — pola yang
/// sama dengan `DriverTopUpStatus` — supaya status yang belum dikenal server tetap aman
/// dibaca (jatuh ke [pending]) dan labelnya hidup di satu tempat.
class CustomerTopUpStatus {
  const CustomerTopUpStatus._(this.wire, this.label);

  final String wire;
  final String label;

  static const pending = CustomerTopUpStatus._('pending', 'Menunggu pembayaran');
  static const paid = CustomerTopUpStatus._('paid', 'Berhasil');
  static const expired = CustomerTopUpStatus._('expired', 'Kedaluwarsa');
  static const failed = CustomerTopUpStatus._('failed', 'Gagal');

  static CustomerTopUpStatus fromWire(String? wire) => switch (wire) {
    'paid' => paid,
    'expired' => expired,
    'failed' => failed,
    _ => pending,
  };

  bool get isPending => wire == pending.wire;
  bool get isPaid => wire == paid.wire;

  @override
  bool operator ==(Object other) =>
      other is CustomerTopUpStatus && other.wire == wire;

  @override
  int get hashCode => wire.hashCode;

  @override
  String toString() => wire;
}

/// Satu baris mutasi saldo (`GET /api/v1/wallet/ledger`).
///
/// `balanceAfter` datang dari server, bukan dihitung dari mutasi sebelumnya: angka yang
/// ditampilkan ke penumpang harus angka yang tercatat di ledger, bukan hasil rekonstruksi
/// klien. Bentuknya kembar dengan `DriverLedgerEntry` milik aplikasi driver.
class CustomerWalletEntry {
  const CustomerWalletEntry({
    required this.id,
    required this.delta,
    required this.reason,
    required this.balanceAfter,
    required this.createdAt,
    this.refOrderId,
  });

  final String id;

  /// Positif = saldo bertambah, negatif = berkurang.
  final int delta;
  final String reason;
  final int balanceAfter;
  final String? refOrderId;
  final DateTime? createdAt;

  factory CustomerWalletEntry.fromJson(Map<String, dynamic> json) => CustomerWalletEntry(
    id: '${json['id'] ?? ''}',
    delta: parseIntValue(json['delta']),
    reason: '${json['reason'] ?? ''}',
    balanceAfter: parseIntValue(json['balance_after']),
    refOrderId: json['ref_order_id'] is String ? '${json['ref_order_id']}' : null,
    createdAt: parseIsoDate(json['created_at']),
  );
}

/// Nama alasan mutasi untuk layar — satu tempat, supaya tidak ada layar yang menampilkan
/// `order_payment` apa adanya.
String customerLedgerReasonLabel(String reason) => switch (reason) {
  'topup' => 'Isi saldo',
  'order_payment' => 'Pembayaran perjalanan',
  'refund' => 'Pengembalian dana',
  'adjustment' => 'Penyesuaian',
  _ => 'Mutasi saldo',
};

/// Satu niat isi saldo (`POST`/`GET /api/v1/wallet/topup`).
///
/// `paymentUrl` hanya berarti selama statusnya masih menunggu pembayaran: begitu lunas,
/// dikedaluwarsakan, atau gagal, tidak ada lagi yang bisa dibuka di sana.
class CustomerTopUpIntent {
  const CustomerTopUpIntent({
    required this.id,
    required this.amount,
    required this.status,
    required this.provider,
    this.paymentUrl,
    this.expiresAt,
    this.paidAt,
    this.createdAt,
  });

  final String id;
  final int amount;
  final CustomerTopUpStatus status;
  final String provider;
  final String? paymentUrl;
  final DateTime? expiresAt;
  final DateTime? paidAt;
  final DateTime? createdAt;

  bool get hasPaymentPage => status.isPending && (paymentUrl?.isNotEmpty ?? false);

  factory CustomerTopUpIntent.fromJson(Map<String, dynamic> json) {
    final url = json['payment_url'];

    return CustomerTopUpIntent(
      id: '${json['id'] ?? ''}',
      amount: parseIntValue(json['amount']),
      status: CustomerTopUpStatus.fromWire(json['status'] as String?),
      provider: '${json['provider'] ?? ''}',
      paymentUrl: url is String && url.isNotEmpty ? url : null,
      expiresAt: parseIsoDate(json['expires_at']),
      paidAt: parseIsoDate(json['paid_at']),
      createdAt: parseIsoDate(json['created_at']),
    );
  }
}
