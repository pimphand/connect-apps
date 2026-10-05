import 'api_models.dart';
import 'models.dart';

/// Model khusus sisi driver.
///
/// Aturan parsing (docs/flutter_driver_app_prompt.md §8): field `snake_case` dibaca lewat
/// konstruktor JSON eksplisit di **satu berkas per entitas**, bukan `@JsonKey` tersebar.
/// Karena itu kelas-kelas di sini sengaja ditulis tangan — tidak memakai `freezed` —
/// supaya bentuk DTO driver (`DriverDTO`, `DriverDetailDTO`, `DriverOfferDTO`,
/// `ChannelOrderOffer`) bisa dibaca apa adanya tanpa mengubah model order milik penumpang
/// yang sudah ter-generate.
///
/// Semua kelas bersifat **toleran**: field yang tidak dikenal diabaikan, dan field yang
/// hilang memakai nilai aman. Sebuah versi server yang lebih baru tidak boleh membuat
/// aplikasi gagal membuka layar; paling buruk satu kartu tampil dengan data kosong.

/// Tanggal ISO 8601 → `DateTime`, `null` kalau tidak bisa dibaca.
DateTime? parseIsoDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

/// Profil driver — `DriverDTO` (`GET /api/v1/driver/me`, `POST /api/v1/driver/availability`).
class DriverProfile {
  const DriverProfile({
    required this.id,
    required this.name,
    required this.phone,
    required this.vehicleType,
    required this.plateNumber,
    required this.status,
    required this.isOnline,
    this.photoUrl,
    this.lastSeenAt,
    this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final String vehicleType;
  final String plateNumber;
  final DriverAccountStatus status;
  final bool isOnline;

  /// Alamat foto profil; `null` = belum diunggah, dan layar menampilkan avatar bawaan.
  ///
  /// Bisa berupa URL penuh (bucket publik) atau jalur relatif milik Worker (keadaan dev),
  /// jadi pemakainya harus melewati `AppConfig.absoluteUrl` sebelum memuatnya.
  final String? photoUrl;

  final DateTime? lastSeenAt;
  final DateTime? createdAt;

  /// `true` kalau akun sudah diverifikasi admin — satu-satunya keadaan yang boleh Online.
  bool get canGoOnline => status == DriverAccountStatus.active;

  factory DriverProfile.fromJson(Map<String, dynamic> json) => DriverProfile(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    phone: '${json['phone'] ?? ''}',
    vehicleType: '${json['vehicle_type'] ?? ''}',
    plateNumber: '${json['plate_number'] ?? ''}',
    status: driverAccountStatusFromWire('${json['status']}'),
    isOnline: json['is_online'] == true,
    photoUrl: _optionalUrl(json['photo_url']),
    lastSeenAt: parseIsoDate(json['last_seen_at']),
    createdAt: parseIsoDate(json['created_at']),
  );

  /// `copyWith` sengaja tidak bisa mengosongkan foto: `photoUrl: null` tetap berarti
  /// "tidak diubah". Layar yang perlu menghapus foto memakai `photoUrl: ''` sebagai penanda,
  /// bukan `null` yang bentrok dengan makna default-nya.
  DriverProfile copyWith({
    bool? isOnline,
    DriverAccountStatus? status,
    String? photoUrl,
  }) => DriverProfile(
    id: id,
    name: name,
    phone: phone,
    vehicleType: vehicleType,
    plateNumber: plateNumber,
    status: status ?? this.status,
    isOnline: isOnline ?? this.isOnline,
    photoUrl: photoUrl == null ? this.photoUrl : (photoUrl.isEmpty ? null : photoUrl),
    lastSeenAt: lastSeenAt,
    createdAt: createdAt,
  );
}

/// Satu dokumen driver (`DriverDocumentDTO`) beserta status verifikasinya.
class DriverDocument {
  const DriverDocument({
    required this.id,
    required this.kind,
    required this.fileUrl,
    this.verifiedAt,
    this.rejectionReason,
  });

  final String id;
  final String kind;
  final String fileUrl;
  final DateTime? verifiedAt;
  final String? rejectionReason;

  bool get verified => verifiedAt != null;

  /// Nama dokumen yang dikenal driver; kode asing ditampilkan apa adanya.
  String get label => switch (kind) {
    'ktp' => 'KTP',
    'sim' => 'SIM',
    'stnk' => 'STNK',
    _ => kind.toUpperCase(),
  };

  factory DriverDocument.fromJson(Map<String, dynamic> json) => DriverDocument(
    id: '${json['id'] ?? ''}',
    kind: '${json['kind'] ?? ''}',
    fileUrl: '${json['file_url'] ?? ''}',
    verifiedAt: parseIsoDate(json['verified_at']),
    rejectionReason: json['rejection_reason'] as String?,
  );
}

/// Profil lengkap + ringkasan — `DriverDetailDTO` (`GET /api/v1/driver/me`).
///
/// `DriverDetailDTO` memperluas `DriverDTO` pada level field yang sama, jadi bagian profilnya
/// dibaca langsung dari JSON yang sama; `location`/`documents`/ringkasan ditambahkan di atasnya.
class DriverDetail {
  const DriverDetail({
    required this.profile,
    required this.documents,
    required this.completedOrders,
    required this.cancelledOrders,
    this.location,
  });

  final DriverProfile profile;
  final ApiRoutePoint? location;
  final List<DriverDocument> documents;
  final int completedOrders;
  final int cancelledOrders;

  factory DriverDetail.fromJson(Map<String, dynamic> json) => DriverDetail(
    profile: DriverProfile.fromJson(json),
    location: json['location'] is Map
        ? _point(Map<String, dynamic>.from(json['location'] as Map))
        : null,
    documents: json['documents'] is List
        ? (json['documents'] as List)
              .whereType<Map>()
              .map((item) => DriverDocument.fromJson(Map<String, dynamic>.from(item)))
              .toList(growable: false)
        : const [],
    completedOrders: (json['completed_orders'] as num?)?.toInt() ?? 0,
    cancelledOrders: (json['cancelled_orders'] as num?)?.toInt() ?? 0,
  );

  DriverDetail copyWith({DriverProfile? profile}) => DriverDetail(
    profile: profile ?? this.profile,
    location: location,
    documents: documents,
    completedOrders: completedOrders,
    cancelledOrders: cancelledOrders,
  );
}

/// Nilai string yang boleh kosong dianggap tidak ada; `null` lebih jujur daripada `''`
/// karena pembacanya bisa bercabang dengan satu pemeriksaan saja.
String? _optionalUrl(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

ApiRoutePoint _point(Map<String, dynamic> json) => ApiRoutePoint(
  lat: (json['lat'] as num?)?.toDouble() ?? 0,
  lng: (json['lng'] as num?)?.toDouble() ?? 0,
);

/// Titik jemput/tujuan dari JSON; titik kosong kalau field-nya tidak ada.
///
/// `ApiLocation` punya field `required`, jadi `fromJson({})` akan melempar — dan satu kartu
/// tawaran yang kehilangan `drop` tidak boleh menjatuhkan seluruh daftar.
ApiLocation _location(Object? value) {
  if (value is! Map) return const ApiLocation(address: '', lat: 0, lng: 0);

  final json = Map<String, dynamic>.from(value);
  return ApiLocation(
    address: '${json['address'] ?? ''}',
    lat: (json['lat'] as num?)?.toDouble() ?? 0,
    lng: (json['lng'] as num?)?.toDouble() ?? 0,
  );
}

/// Satu kartu tawaran order untuk driver.
///
/// Dua bentuk wire mengalir ke model ini:
///
/// 1. `DriverOfferDTO` — snapshot `GET /api/v1/driver/orders/available` (bentuk `OrderDTO`
///    dengan `customer` hanya `{id, name}`).
/// 2. `ChannelOrderOffer` — payload event `order.available` di kanal feed tawaran
///    (bentuk datar: tidak ada `customer` bersarang, ada `customer_name`).
///
/// Keduanya di [DriverOffer] supaya kartu di beranda tidak perlu tahu dari jalur mana
/// datanya datang (aturan §5.3: kanal hanya menggantikan "bertanya berkala", isinya sama).
class DriverOffer {
  const DriverOffer({
    required this.id,
    required this.code,
    required this.status,
    required this.serviceType,
    required this.pickup,
    required this.drop,
    required this.distanceMeters,
    required this.total,
    required this.paymentMethod,
    this.customerName,
    this.distanceToPickupMeters,
    this.createdAt,
    this.expiresAt,
  });

  /// Id order yang ditawarkan (field `order_id` di payload kanal).
  final String id;
  final String code;
  final OrderStatus status;
  final String serviceType;
  final String? customerName;
  final ApiLocation pickup;
  final ApiLocation drop;
  final int distanceMeters;
  final int total;
  final String paymentMethod;

  /// Jarak driver → titik jemput saat data dibuat; `null` kalau posisi driver belum ada.
  final int? distanceToPickupMeters;
  final DateTime? createdAt;

  /// Batas akhir jendela tawaran (UTC). Kartu yang melewatinya harus hilang walau event
  /// penghapusan dari server terlambat — jam server tetap yang menentukan, ini hanya jaring
  /// pengaman tampilan. `null` = tawaran tanpa jendela (mis. siaran radius / daftar biasa).
  final DateTime? expiresAt;

  /// Sisa detik jendela tawaran; `null` kalau tidak ada batas waktu.
  int? secondsUntilExpiry(DateTime now) {
    final at = expiresAt;
    if (at == null) return null;
    return at.difference(now).inSeconds;
  }

  /// Layanan yang dikenali aplikasi driver (`ojek`, `motor`, `car`).
  ///
  /// Server sudah menyaring penawaran per jenis kendaraan driver (`SERVICE_VEHICLE_TYPE`),
  /// jadi klien tidak menebak kendaraannya sendiri — cukup membuang layanan yang tidak dikenal
  /// supaya versi aplikasi lama tetap aman ketika server menambah layanan baru.
  static const supportedServiceTypes = {'ojek', 'motor', 'car'};

  bool get isSupportedService => supportedServiceTypes.contains(serviceType);

  bool get isCash => paymentMethod == 'cash';

  /// Kartu dari snapshot daftar; `null` untuk order yang bukan motor.
  static DriverOffer? tryFromJson(Map<String, dynamic> json) {
    final offer = DriverOffer(
      id: '${json['id'] ?? ''}',
      code: '${json['code'] ?? ''}',
      status: orderStatusFromWire('${json['status']}'),
      serviceType: '${json['service_type'] ?? ''}',
      customerName: json['customer'] is Map
          ? '${(json['customer'] as Map)['name'] ?? ''}'
          : null,
      pickup: _location(json['pickup']),
      drop: _location(json['drop']),
      distanceMeters: (json['distance_meters'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      paymentMethod: '${json['payment_method'] ?? 'cash'}',
      distanceToPickupMeters: (json['distance_to_pickup_meters'] as num?)?.toInt(),
      createdAt: parseIsoDate(json['created_at']),
      expiresAt: parseIsoDate(json['expires_at']),
    );

    // Menyaring di sini — bukan di layar — supaya tidak ada layar yang bisa lupa
    // membuang layanan yang tidak dikenal.
    return offer.isSupportedService ? offer : null;
  }

  /// Kartu dari event `order.available` di kanal feed tawaran.
  factory DriverOffer.fromChannelJson(Map<String, dynamic> json) {
    final name = '${json['customer_name'] ?? ''}';

    return DriverOffer(
      id: '${json['order_id'] ?? ''}',
      code: '${json['code'] ?? ''}',
      status: orderStatusFromWire('${json['status'] ?? 'pending'}'),
      serviceType: '${json['service_type'] ?? ''}',
      customerName: name.isEmpty ? null : name,
      pickup: _location(json['pickup']),
      drop: _location(json['drop']),
      distanceMeters: (json['distance_meters'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      paymentMethod: '${json['payment_method'] ?? 'cash'}',
      distanceToPickupMeters: (json['distance_to_pickup_meters'] as num?)?.toInt(),
      createdAt: parseIsoDate(json['created_at']),
      expiresAt: parseIsoDate(json['expires_at']),
    );
  }
}

/// Respons `POST /api/v1/driver/auth/login` — profil + token audience `connect-driver`.
///
/// Bentuknya berbeda dari sesi penumpang (profilnya bernama `driver`, bukan `user`), jadi
/// modelnya dipisah alih-alih memaksakan satu kelas dengan `user` opsional.
class DriverAuthSession {
  const DriverAuthSession({
    required this.driver,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
  });

  final DriverProfile driver;
  final String accessToken;
  final String refreshToken;
  final int expiresIn;

  factory DriverAuthSession.fromJson(Map<String, dynamic> json) {
    final driver = json['driver'];

    return DriverAuthSession(
      driver: driver is Map
          ? DriverProfile.fromJson(Map<String, dynamic>.from(driver))
          : DriverProfile.fromJson(json),
      accessToken: '${json['access_token'] ?? ''}',
      refreshToken: '${json['refresh_token'] ?? ''}',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 900,
    );
  }
}

/// Angka yang toleran terhadap bentuk kiriman server (`20000`, `20000.0`, `"20000"`).
///
/// Uang di server selalu integer rupiah, tetapi JSON tidak punya tipe integer sendiri —
/// kolom `bigint` bisa sampai sebagai string di sebagian jalur. Nilai yang tidak terbaca
/// jatuh ke [fallback], bukan melempar: satu field aneh tidak boleh menggagalkan layar.
int parseIntValue(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;

  return fallback;
}

/// Saldo dompet driver (`GET /api/v1/driver/wallet`).
///
/// Aturan top up ikut dibawa server (`min_amount`, `max_amount`, `available`) alih-alih
/// disalin di aplikasi: satu angka yang berubah di server tidak boleh membuat formulir di
/// sini memvalidasi aturan yang sudah tidak berlaku.
class DriverWallet {
  const DriverWallet({
    required this.balance,
    required this.currency,
    required this.minOnlineBalance,
    required this.topUpAvailable,
    required this.minTopUpAmount,
    required this.maxTopUpAmount,
  });

  final int balance;
  final String currency;

  /// Saldo minimum untuk boleh Online. Dikirim server bersama saldo supaya beranda bisa
  /// menjelaskan syaratnya sebelum driver menekan sakelar — bukan hanya menampilkan
  /// penolakan setelahnya.
  final int minOnlineBalance;

  /// Saldo saat ini tidak cukup untuk mulai Online.
  bool get belowOnlineMinimum => balance < minOnlineBalance;

  /// `false` = gateway pembayaran belum dikonfigurasi di server; tombol top up harus mati.
  final bool topUpAvailable;
  final int minTopUpAmount;
  final int maxTopUpAmount;

  factory DriverWallet.fromJson(Map<String, dynamic> json) {
    final topup = json['topup'] is Map
        ? Map<String, dynamic>.from(json['topup'] as Map)
        : const <String, dynamic>{};

    return DriverWallet(
      balance: parseIntValue(json['balance']),
      currency: '${json['currency'] ?? 'IDR'}',
      minOnlineBalance: parseIntValue(json['min_online_balance'], fallback: 10_000),
      topUpAvailable: topup['available'] == true,
      minTopUpAmount: parseIntValue(topup['min_amount'], fallback: 10_000),
      maxTopUpAmount: parseIntValue(topup['max_amount'], fallback: 1_000_000),
    );
  }
}

/// Satu baris mutasi saldo (`GET /api/v1/driver/wallet/ledger`).
///
/// `balanceAfter` datang dari server, bukan dihitung dari mutasi sebelumnya: angka yang
/// ditampilkan ke driver harus angka yang tercatat di ledger, bukan hasil rekonstruksi klien.
class DriverLedgerEntry {
  const DriverLedgerEntry({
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

  factory DriverLedgerEntry.fromJson(Map<String, dynamic> json) => DriverLedgerEntry(
    id: '${json['id'] ?? ''}',
    delta: parseIntValue(json['delta']),
    reason: '${json['reason'] ?? ''}',
    balanceAfter: parseIntValue(json['balance_after']),
    refOrderId: json['ref_order_id'] is String ? '${json['ref_order_id']}' : null,
    createdAt: parseIsoDate(json['created_at']),
  );
}

/// Nama alasan mutasi untuk layar — satu tempat, supaya tidak ada layar yang menampilkan
/// `trip_earning` apa adanya.
String driverLedgerReasonLabel(String reason) => switch (reason) {
  'trip_earning' => 'Penghasilan perjalanan',
  'platform_fee' => 'Biaya layanan',
  'topup' => 'Top up saldo',
  'adjustment' => 'Penyesuaian',
  _ => 'Mutasi saldo',
};

/// Status satu niat top up. Tidak ada jalan kembali ke [pending] setelah diputuskan.
class DriverTopUpStatus {
  const DriverTopUpStatus._(this.wire, this.label);

  final String wire;
  final String label;

  static const pending = DriverTopUpStatus._('pending', 'Menunggu pembayaran');
  static const paid = DriverTopUpStatus._('paid', 'Berhasil');
  static const expired = DriverTopUpStatus._('expired', 'Kedaluwarsa');
  static const failed = DriverTopUpStatus._('failed', 'Gagal');

  static DriverTopUpStatus fromWire(String? wire) => switch (wire) {
    'paid' => paid,
    'expired' => expired,
    'failed' => failed,
    _ => pending,
  };

  bool get isPending => wire == pending.wire;
  bool get isPaid => wire == paid.wire;

  @override
  bool operator ==(Object other) => other is DriverTopUpStatus && other.wire == wire;

  @override
  int get hashCode => wire.hashCode;

  @override
  String toString() => wire;
}

/// Satu niat top up (`POST/GET /api/v1/driver/wallet/topup`).
///
/// `paymentUrl` hanya berarti selama statusnya masih menunggu pembayaran: begitu lunas,
/// dibatalkan, atau kedaluwarsa, tidak ada lagi yang bisa dibuka di sana.
class DriverTopUpIntent {
  const DriverTopUpIntent({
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
  final DriverTopUpStatus status;
  final String provider;
  final String? paymentUrl;
  final DateTime? expiresAt;
  final DateTime? paidAt;
  final DateTime? createdAt;

  bool get hasPaymentPage => status.isPending && (paymentUrl?.isNotEmpty ?? false);

  factory DriverTopUpIntent.fromJson(Map<String, dynamic> json) {
    final url = json['payment_url'];

    return DriverTopUpIntent(
      id: '${json['id'] ?? ''}',
      amount: parseIntValue(json['amount']),
      status: DriverTopUpStatus.fromWire(json['status'] as String?),
      provider: '${json['provider'] ?? ''}',
      paymentUrl: url is String && url.isNotEmpty ? url : null,
      expiresAt: parseIsoDate(json['expires_at']),
      paidAt: parseIsoDate(json['paid_at']),
      createdAt: parseIsoDate(json['created_at']),
    );
  }
}
