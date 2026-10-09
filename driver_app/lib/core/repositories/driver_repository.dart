import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../device/device_info_service.dart';
import '../models/api_models.dart';
import '../models/driver_models.dart';
import '../models/models.dart';
import '../network/api_client.dart';

/// Satu-satunya pintu ke data driver. Fitur bergantung pada interface ini, bukan pada Dio —
/// sama polanya dengan `BookingRepository` di `customer_app`, tetapi seluruh endpoint di
/// sini milik realm `connect-driver` (§7 `docs/flutter_driver_app_prompt.md`).
///
/// Aturan yang dipegang di sini:
///
/// * `error.code` yang dipakai layar untuk bercabang; repository tidak pernah menebak dari
///   `message` (§7.1) — pesannya sudah diterjemahkan `ApiException`.
/// * **Snapshot vs kanal**: `availableOrders` dipanggil sekali per sambungan kanal,
///   `reportLocation` adalah aliran data posisi (bukan pembacaan berkala). Tidak ada metode
///   di sini yang dimaksudkan dipanggil dengan `Timer.periodic` (§5.3).
/// * Tawaran dengan layanan yang tidak dikenal dibuang **di repository** juga (bukan hanya di
///   model), supaya tidak ada jalur yang bisa menampilkannya. Pencocokan kendaraan adalah
///   urusan server.
abstract class DriverRepository {
  /// Masuk dengan nomor telepon + kata sandi.
  Future<DriverAuthSession> login({required String phone, required String password});

  /// Mendaftar dari aplikasi (nama, telepon, sandi, plat). Akun lahir `pending`.
  Future<DriverAuthSession> register({
    required String name,
    required String phone,
    required String password,
    required String plateNumber,
    String vehicleType,
  });

  /// Masuk **atau** daftar lewat Google (`POST /api/v1/driver/auth/google`).
  ///
  /// Dua kemungkinan: akun Google sudah terdaftar → sesi keluar; belum ada → server
  /// menjawab `GOOGLE_PROFILE_REQUIRED` (melempar `ApiException` dengan kode itu) kecuali
  /// klien ikut mengirim data kendaraan yang **lengkap**. Karena itu keempat field profil
  /// hanya boleh dikirim bersamaan — sebagian ditolak skema server.
  Future<DriverAuthSession> googleSignIn({
    required String idToken,
    String? name,
    String? phone,
    String? plateNumber,
    String? vehicleType,
  });

  // Foto profil tidak punya metode di sini dengan sengaja: ia diatur admin lewat dashboard,
  // dan aplikasi hanya membacanya (`GET /api/v1/driver/me/photo`) — tidak ada jalur tulis
  // yang perlu disediakan untuk driver.

  /// Mengunggah satu dokumen (`ktp`/`sim`/`stnk`) menggantikan yang lama.
  Future<DriverDetail> uploadDocument({
    required String kind,
    required List<int> bytes,
    required String filename,
    String? contentType,
  });

  /// Profil + dokumen + ringkasan order (`GET /api/v1/driver/me`).
  Future<DriverDetail> me();

  /// Menyalakan/mematikan status Online sekaligus menaruh posisi awal.
  Future<DriverProfile> setAvailability({
    required bool isOnline,
    double? lat,
    double? lng,
  });

  /// Satu laporan posisi terbaru (di-single-flight oleh pemanggil).
  Future<void> reportLocation({required double lat, required double lng});

  /// Mendaftarkan token perangkat untuk notifikasi push saat ada order baru (butir #3 fase 2).
  ///
  /// Idempoten di server (upsert pada token), jadi memanggilnya ulang hanya menyegarkan
  /// `last_seen_at` — bukan membuat baris baru.
  Future<void> registerDevice({required String token, required String platform});

  /// Melupakan perangkat saat driver keluar, supaya ponsel itu tidak lagi menerima notifikasi.
  Future<void> forgetDevice({required String token});

  /// Snapshot tawaran order di sekitar driver.
  ///
  /// Radius **tidak** dikirim klien: server memakai pengaturan dashboard yang sedang berlaku,
  /// sehingga mengubahnya di sana langsung berlaku untuk semua klien tanpa rilis ulang.
  Future<List<DriverOffer>> availableOrders({
    double? lat,
    double? lng,
    int limit = 20,
  });

  /// Order milik driver — dipakai memulihkan order aktif dan mengisi riwayat.
  Future<ApiPage<ApiOrder>> listOrders({OrderStatus? status, String? cursor, int limit = 20});

  /// Detail satu order milik driver (404 bila bukan miliknya).
  Future<ApiOrder> getOrder(String orderId);

  /// `pending|searching_driver|driver_assigned` → `driver_assigned`.
  Future<ApiOrder> acceptOrder(String orderId);

  /// Menolak tawaran/daftar order. Server mencatatnya supaya order itu tidak ditawari lagi
  /// ke driver ini; status order tidak berubah.
  Future<void> declineOrder(String orderId);

  /// `driver_assigned` → `driver_arriving`.
  Future<ApiOrder> markArriving(String orderId);

  /// `driver_arriving` → `driver_arrived`.
  Future<ApiOrder> markArrived(String orderId);

  /// Tombol "sudah sampai" (idempoten): `driver_arriving → driver_arrived → trip_started`.
  Future<ApiOrder> pickupComplete(String orderId);

  /// `driver_arrived` → `trip_started`.
  Future<ApiOrder> startTrip(String orderId);

  /// `trip_started` → `completed` (memicu debit ConnectPay).
  Future<ApiOrder> completeTrip(String orderId);

  /// Rute dari server + progres ikon motor. Tanpa `leg`, server memilih dari status order.
  Future<ApiOrderRouteResult> getOrderRoute(
    String orderId, {
    RouteLeg? leg,
    bool includeRoute = true,
  });

  /// Tiket kanal order (`POST /api/v1/orders/{id}/channel-ticket`) — umur 60 detik.
  Future<ApiChannelTicket> getOrderChannelTicket(String orderId);

  /// Tiket kanal **feed tawaran** (`POST /api/v1/driver/orders/channel-ticket`).
  Future<ApiChannelTicket> getDriverOffersTicket();

  /// Riwayat percakapan order. `after` = penambal celah saat kanal tersambung ulang;
  /// `cursor` = halaman yang lebih lama. Panggilan ini **menandai terbaca** di server.
  Future<ApiPage<ApiChatMessage>> getOrderMessages(
    String orderId, {
    int limit = 50,
    String? after,
    String? cursor,
  });

  Future<ApiChatMessage> sendOrderMessage(String orderId, String body);

  Future<ApiChatMessage> sendOrderImageMessage(
    String orderId, {
    required List<int> bytes,
    required String filename,
    required String contentType,
  });

  /// Saldo dompet + aturan top up yang berlaku (`GET /api/v1/driver/wallet`).
  Future<DriverWallet> getWallet();

  /// Mutasi saldo, terbaru dulu (`GET /api/v1/driver/wallet/ledger`).
  Future<ApiPage<DriverLedgerEntry>> listWalletLedger({String? cursor, int limit = 20});

  /// Membuat niat top up (`POST /api/v1/driver/wallet/topup`) — saldo **belum** bertambah
  /// sampai gateway mengabarkan pembayarannya diterima.
  Future<DriverTopUpIntent> createTopUp(int amount);

  /// Status satu niat top up (`GET /api/v1/driver/wallet/topup/{id}`).
  ///
  /// Dipanggil sebagai reaksi atas tindakan pengguna (kembali dari halaman pembayaran, atau
  /// menekan "Cek status") — bukan berkala (§5.3).
  Future<DriverTopUpIntent> getTopUp(String id);

  /// Tagihan top up yang masih menunggu pembayaran, atau `null` kalau tidak ada
  /// (`GET /api/v1/driver/wallet/topup/active`).
  ///
  /// Dibaca sekali saat layar top up dibuka: kalau ternyata masih ada tagihan yang belum
  /// selesai, yang ditampilkan adalah tagihan itu — bukan formulir nominal yang akan ditolak
  /// server.
  Future<DriverTopUpIntent?> getActiveTopUp();

  /// Riwayat top up milik driver, terbaru dulu (`GET /api/v1/driver/wallet/topups`).
  ///
  /// Berbeda dari [listWalletLedger] yang memuat setiap mutasi saldo: di sini hanya niat top
  /// up beserta status dan waktunya. Pertanyaannya "top up saya yang mana yang sudah masuk",
  /// bukan "kok saldo saya berubah".
  Future<ApiPage<DriverTopUpIntent>> listTopUps({String? cursor, int limit = 20});

  /// Mencabut refresh token di server; kegagalan diabaikan pemanggil.
  Future<void> logout();
}

/// Hasil `GET /api/v1/orders/{id}/route`: `{ route, progress }`.
///
/// Dijadikan satu tipe karena keduanya selalu dipakai bersama (geometri + posisi motor);
/// memisahkannya hanya akan membuat pemanggil menyimpan dua field yang saling terkait.
class ApiOrderRouteResult {
  const ApiOrderRouteResult({required this.route, this.progress});

  final ApiRoute route;
  final ApiRouteProgress? progress;
}

class HttpDriverRepository implements DriverRepository {
  HttpDriverRepository(this._client, this._devices);

  final ApiClient _client;
  final DeviceInfoService _devices;

  @override
  Future<DriverAuthSession> login({required String phone, required String password}) async {
    // Info perangkat menemani login untuk audit; `ip` diisi server dari header.
    final device = await _devices.collect();

    final json = await _client.postJson(
      '/api/v1/driver/auth/login',
      body: {'phone': phone.trim(), 'password': password, 'device': device},
    );

    return DriverAuthSession.fromJson(json);
  }

  @override
  Future<DriverAuthSession> register({
    required String name,
    required String phone,
    required String password,
    required String plateNumber,
    String vehicleType = 'motor',
  }) async {
    final json = await _client.postJson(
      '/api/v1/driver/auth/register',
      body: {
        'name': name.trim(),
        'phone': phone.trim(),
        'password': password,
        'vehicle_type': vehicleType,
        // Server menormalkan ulang (huruf besar, tanpa spasi); dikirim apa adanya supaya
        // pengguna melihat persis apa yang ia tulis bila ditolak.
        'plate_number': plateNumber.trim(),
      },
    );

    return DriverAuthSession.fromJson(json);
  }

  @override
  Future<DriverAuthSession> googleSignIn({
    required String idToken,
    String? name,
    String? phone,
    String? plateNumber,
    String? vehicleType,
  }) async {
    final device = await _devices.collect();

    final body = <String, dynamic>{'id_token': idToken, 'device': device};
    // Keempatnya hanya dikirim saat pendaftaran pertama (lihat kontrak di interface):
    // server menolak pengiriman setengah-setengah, jadi isinya semua atau tidak sama sekali.
    if (name != null) body['name'] = name.trim();
    if (phone != null) body['phone'] = phone.trim();
    if (vehicleType != null) body['vehicle_type'] = vehicleType;
    // Server menormalkan ulang (huruf besar, tanpa spasi) seperti pendaftaran biasa.
    if (plateNumber != null) body['plate_number'] = plateNumber.trim();

    final json = await _client.postJson('/api/v1/driver/auth/google', body: body);

    return DriverAuthSession.fromJson(json);
  }

  @override
  Future<DriverDetail> uploadDocument({
    required String kind,
    required List<int> bytes,
    required String filename,
    String? contentType,
  }) async {
    final json = await _client.postMultipart(
      '/api/v1/driver/me/documents/$kind',
      field: 'document',
      bytes: bytes,
      filename: filename,
      contentType: contentType,
    );

    return DriverDetail.fromJson(json);
  }

  @override
  Future<DriverDetail> me() async {
    final json = await _client.getJson('/api/v1/driver/me');
    return DriverDetail.fromJson(json);
  }

  @override
  Future<DriverProfile> setAvailability({
    required bool isOnline,
    double? lat,
    double? lng,
  }) async {
    final json = await _client.postJson(
      '/api/v1/driver/availability',
      body: {'is_online': isOnline, 'lat': ?lat, 'lng': ?lng},
    );

    return DriverProfile.fromJson(json);
  }

  @override
  Future<void> reportLocation({required double lat, required double lng}) {
    return _client.postVoid(
      '/api/v1/driver/location',
      body: {'lat': lat, 'lng': lng},
    );
  }

  @override
  Future<void> registerDevice({required String token, required String platform}) async {
    // Balasannya hanya `{ registered: true }` — pendaftaran tidak mengubah apa pun yang
    // ditampilkan aplikasi, jadi tidak ada model yang perlu dibuat dari responsnya.
    await _client.postJson(
      '/api/v1/driver/devices',
      body: {'token': token, 'platform': platform},
    );
  }

  @override
  Future<void> forgetDevice({required String token}) async {
    await _client.deleteJson('/api/v1/driver/devices', body: {'token': token});
  }

  @override
  Future<List<DriverOffer>> availableOrders({
    double? lat,
    double? lng,
    int limit = 20,
  }) async {
    final page = await _client.getPage<DriverOffer?>(
      '/api/v1/driver/orders/available',
      query: {
        'lat': ?lat,
        'lng': ?lng,
        'limit': limit,
      },
      parse: DriverOffer.tryFromJson,
    );

    // Order yang layanannya tidak dikenal sudah punya `null` dari parser — buang di sini juga
    // supaya lapisan layar tidak perlu tahu aturan itu.
    return page.items.whereType<DriverOffer>().toList(growable: false);
  }

  @override
  Future<ApiPage<ApiOrder>> listOrders({
    OrderStatus? status,
    String? cursor,
    int limit = 20,
  }) {
    // Dihitung di luar literal peta: `orderStatusToWire` butuh status yang tidak null,
    // sementara `?statusWire` baru bisa dipakai kalau nilainya sudah berbentuk nullable.
    final statusWire = status == null ? null : orderStatusToWire(status);

    return _client.getPage<ApiOrder>(
      '/api/v1/driver/orders',
      query: {
        'status': ?statusWire,
        'cursor': ?cursor,
        'limit': limit,
      },
      parse: ApiOrder.fromJson,
    );
  }

  @override
  Future<ApiOrder> getOrder(String orderId) async {
    final json = await _client.getJson('/api/v1/driver/orders/$orderId');
    return ApiOrder.fromJson(json);
  }

  @override
  Future<ApiOrder> acceptOrder(String orderId) => _action('/api/v1/orders/$orderId/accept');

  @override
  Future<void> declineOrder(String orderId) async {
    await _client.postVoid('/api/v1/orders/$orderId/decline');
  }

  @override
  Future<ApiOrder> markArriving(String orderId) => _action('/api/v1/orders/$orderId/arriving');

  @override
  Future<ApiOrder> markArrived(String orderId) => _action('/api/v1/orders/$orderId/arrive');

  @override
  Future<ApiOrder> pickupComplete(String orderId) =>
      _action('/api/v1/orders/$orderId/pickup-complete');

  @override
  Future<ApiOrder> startTrip(String orderId) => _action('/api/v1/orders/$orderId/start');

  @override
  Future<ApiOrder> completeTrip(String orderId) => _action('/api/v1/orders/$orderId/complete');

  /// Semua aksi transisi berbentuk sama: POST tanpa body, balasannya `OrderDetailDTO`.
  ///
  /// Sengaja **tanpa** `Idempotency-Key`: server menjadikan transisinya idempoten lewat
  /// state machine (`409 ORDER_INVALID_STATUS` untuk percobaan kedua), jadi kunci idempotensi
  /// hanya akan menyembunyikan percobaan ganda di balik "sukses" palsu.
  Future<ApiOrder> _action(String path) async {
    final json = await _client.postJson(path);
    return ApiOrder.fromJson(json);
  }

  @override
  Future<ApiOrderRouteResult> getOrderRoute(
    String orderId, {
    RouteLeg? leg,
    bool includeRoute = true,
  }) async {
    final json = await _client.getJson(
      '/api/v1/orders/$orderId/route',
      query: {
        if (leg != null) 'leg': routeLegToWire(leg),
        'include_route': includeRoute ? 'true' : 'false',
      },
    );

    final route = json['route'];
    final progress = json['progress'];

    return ApiOrderRouteResult(
      route: ApiRoute.fromJson(Map<String, dynamic>.from(route as Map)),
      progress: progress is Map
          ? ApiRouteProgress.fromJson(Map<String, dynamic>.from(progress))
          : null,
    );
  }

  @override
  Future<ApiChannelTicket> getOrderChannelTicket(String orderId) async {
    final json = await _client.postJson('/api/v1/orders/$orderId/channel-ticket');
    return ApiChannelTicket.fromJson(json);
  }

  @override
  Future<ApiChannelTicket> getDriverOffersTicket() async {
    final json = await _client.postJson('/api/v1/driver/orders/channel-ticket');
    return ApiChannelTicket.fromJson(json);
  }

  @override
  Future<ApiPage<ApiChatMessage>> getOrderMessages(
    String orderId, {
    int limit = 50,
    String? after,
    String? cursor,
  }) {
    return _client.getPage<ApiChatMessage>(
      '/api/v1/orders/$orderId/messages',
      query: {'limit': limit, 'after': ?after, 'cursor': ?cursor},
      parse: ApiChatMessage.fromJson,
    );
  }

  @override
  Future<ApiChatMessage> sendOrderMessage(String orderId, String body) async {
    final json = await _client.postJson(
      '/api/v1/orders/$orderId/messages',
      body: {'body': body},
    );

    return ApiChatMessage.fromJson(json);
  }

  @override
  Future<ApiChatMessage> sendOrderImageMessage(
    String orderId, {
    required List<int> bytes,
    required String filename,
    required String contentType,
  }) async {
    final json = await _client.postMultipart(
      '/api/v1/orders/$orderId/messages/image',
      field: 'image',
      bytes: bytes,
      filename: filename,
      contentType: contentType,
    );

    return ApiChatMessage.fromJson(json);
  }

  @override
  Future<DriverWallet> getWallet() async {
    final json = await _client.getJson('/api/v1/driver/wallet');
    return DriverWallet.fromJson(json);
  }

  @override
  Future<ApiPage<DriverLedgerEntry>> listWalletLedger({String? cursor, int limit = 20}) {
    return _client.getPage<DriverLedgerEntry>(
      '/api/v1/driver/wallet/ledger',
      query: {'cursor': ?cursor, 'limit': limit},
      parse: DriverLedgerEntry.fromJson,
    );
  }

  @override
  Future<DriverTopUpIntent> createTopUp(int amount) async {
    final json = await _client.postJson(
      '/api/v1/driver/wallet/topup',
      body: {'amount': amount},
    );

    return DriverTopUpIntent.fromJson(json);
  }

  @override
  Future<DriverTopUpIntent> getTopUp(String id) async {
    final json = await _client.getJson('/api/v1/driver/wallet/topup/$id');
    return DriverTopUpIntent.fromJson(json);
  }

  @override
  Future<DriverTopUpIntent?> getActiveTopUp() async {
    final json = await _client.getJson('/api/v1/driver/wallet/topup/active');
    final intent = json['intent'];

    // `null` adalah jawaban yang sah di sini — artinya tidak ada yang menunggu.
    return intent is Map
        ? DriverTopUpIntent.fromJson(Map<String, dynamic>.from(intent))
        : null;
  }

  @override
  Future<ApiPage<DriverTopUpIntent>> listTopUps({String? cursor, int limit = 20}) {
    return _client.getPage<DriverTopUpIntent>(
      '/api/v1/driver/wallet/topups',
      query: {'cursor': ?cursor, 'limit': limit},
      parse: DriverTopUpIntent.fromJson,
    );
  }

  @override
  Future<void> logout() async {
    try {
      await _client.postVoid('/api/v1/driver/auth/logout');
    } catch (_) {
      // Sesi lokal tetap dihapus pemanggil; token yang gagal dicabut akan kedaluwarsa sendiri.
    }
  }
}

final driverRepositoryProvider = Provider<DriverRepository>(
  (ref) => HttpDriverRepository(
    ref.watch(apiClientProvider),
    ref.watch(deviceInfoServiceProvider),
  ),
);
