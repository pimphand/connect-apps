import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class User with _$User {
  const factory User({
    required String id,
    required String name,
    required String phone,
    String? avatarUrl,
  }) = _User;

  factory User.fromJson(Map<String, dynamic> json) => _$UserFromJson(json);
}

@freezed
abstract class LocationPoint with _$LocationPoint {
  const factory LocationPoint({
    required double latitude,
    required double longitude,
    required String address,
  }) = _LocationPoint;

  factory LocationPoint.fromJson(Map<String, dynamic> json) =>
      _$LocationPointFromJson(json);
}

@freezed
abstract class ServiceType with _$ServiceType {
  const factory ServiceType({
    required String id,
    required String name,
    required String description,
    required bool available,
  }) = _ServiceType;

  factory ServiceType.fromJson(Map<String, dynamic> json) =>
      _$ServiceTypeFromJson(json);
}

@freezed
abstract class FareEstimate with _$FareEstimate {
  const factory FareEstimate({
    required String serviceId,
    required int distanceMeters,
    required int durationSeconds,
    required int baseFare,
    required int discount,
    required int totalFare,
  }) = _FareEstimate;

  factory FareEstimate.fromJson(Map<String, dynamic> json) =>
      _$FareEstimateFromJson(json);
}

@freezed
abstract class PaymentMethod with _$PaymentMethod {
  const factory PaymentMethod({
    required String id,
    required String name,
    required bool available,
  }) = _PaymentMethod;

  factory PaymentMethod.fromJson(Map<String, dynamic> json) =>
      _$PaymentMethodFromJson(json);
}

enum OrderStatus {
  pending,
  searchingDriver,
  driverAssigned,
  driverArriving,
  driverArrived,
  tripStarted,
  completed,
  cancelled,
}

/// Nama status di jaringan (`snake_case`) — lihat `admin_api/src/types/orders.ts`.
String orderStatusToWire(OrderStatus status) => switch (status) {
  OrderStatus.pending => 'pending',
  OrderStatus.searchingDriver => 'searching_driver',
  OrderStatus.driverAssigned => 'driver_assigned',
  OrderStatus.driverArriving => 'driver_arriving',
  OrderStatus.driverArrived => 'driver_arrived',
  OrderStatus.tripStarted => 'trip_started',
  OrderStatus.completed => 'completed',
  OrderStatus.cancelled => 'cancelled',
};

OrderStatus orderStatusFromWire(String value) => switch (value) {
  'searching_driver' => OrderStatus.searchingDriver,
  'driver_assigned' => OrderStatus.driverAssigned,
  'driver_arriving' => OrderStatus.driverArriving,
  'driver_arrived' => OrderStatus.driverArrived,
  'trip_started' => OrderStatus.tripStarted,
  'completed' => OrderStatus.completed,
  'cancelled' => OrderStatus.cancelled,
  _ => OrderStatus.pending,
};

/// Label Indonesia status order — **satu map dipakai semua layar** (aturan §18 poin 8
/// di `docs/flutter_driver_app_prompt.md`). Nilainya sama dengan `src/lib/order-status.ts`
/// di backend supaya driver dan dashboard menamai keadaan yang sama dengan kata yang sama.
String orderStatusLabel(OrderStatus status) => switch (status) {
  OrderStatus.pending => 'Menunggu',
  OrderStatus.searchingDriver => 'Mencari driver',
  OrderStatus.driverAssigned => 'Driver ditugaskan',
  OrderStatus.driverArriving => 'Driver menuju lokasi',
  OrderStatus.driverArrived => 'Driver tiba',
  OrderStatus.tripStarted => 'Dalam perjalanan',
  OrderStatus.completed => 'Selesai',
  OrderStatus.cancelled => 'Dibatalkan',
};

/// Status yang berarti "order ini masih berjalan untuk driver ini".
///
/// Dipakai untuk memulihkan order aktif saat aplikasi dibuka ulang
/// (`GET /api/v1/driver/orders`) dan untuk memutuskan apakah beranda boleh
/// menampilkan tawaran order baru.
bool isActiveOrderStatus(OrderStatus status) => switch (status) {
  OrderStatus.driverAssigned ||
  OrderStatus.driverArriving ||
  OrderStatus.driverArrived ||
  OrderStatus.tripStarted => true,
  OrderStatus.pending ||
  OrderStatus.searchingDriver ||
  OrderStatus.completed ||
  OrderStatus.cancelled => false,
};

/// Status akun driver (`drivers.status` di backend).
///
/// `pending` boleh masuk aplikasi (supaya ia melihat layar "menunggu verifikasi")
/// tetapi **tidak boleh** Online atau menerima order; `suspended` ditolak sejak login.
enum DriverAccountStatus { pending, active, suspended }

DriverAccountStatus driverAccountStatusFromWire(String value) => switch (value) {
  'active' => DriverAccountStatus.active,
  'suspended' => DriverAccountStatus.suspended,
  _ => DriverAccountStatus.pending,
};

String driverAccountStatusLabel(DriverAccountStatus status) => switch (status) {
  DriverAccountStatus.pending => 'Menunggu verifikasi',
  DriverAccountStatus.active => 'Aktif',
  DriverAccountStatus.suspended => 'Ditangguhkan',
};

/// Leg rute yang dikenal server (`admin_api/src/types/routes.ts`).
///
/// - [RouteLeg.pickup] : posisi driver → titik jemput (dipakai selama penjemputan).
/// - [RouteLeg.trip]   : titik jemput → tujuan (setelah `trip_started`).
///
/// Garis rute **tidak** dihitung di app: server menyimpannya supaya peta penumpang
/// dan driver identik (lihat `docs/route_tracking_flow.md`).
enum RouteLeg { pickup, trip }

String routeLegToWire(RouteLeg leg) => leg == RouteLeg.pickup ? 'pickup' : 'trip';

RouteLeg routeLegFromWire(String value) =>
    value == 'pickup' ? RouteLeg.pickup : RouteLeg.trip;

String routeLegLabel(RouteLeg leg) =>
    leg == RouteLeg.pickup ? 'Menuju titik jemput' : 'Menuju titik tujuan';

/// Siapa penulis sebuah pesan chat (`docs/chat_api.md`).
///
/// Server selalu mengirim **peran**, bukan hanya id: penumpang dan driver memakai realm
/// token yang berbeda, jadi id keduanya tidak bisa dibandingkan silang untuk menebak
/// "ini pesan saya atau bukan". Staf belum ikut dalam percakapan (v1).
enum ChatSenderRole { customer, driver }

String chatSenderRoleToWire(ChatSenderRole role) =>
    role == ChatSenderRole.driver ? 'driver' : 'customer';

ChatSenderRole chatSenderRoleFromWire(String value) =>
    value == 'driver' ? ChatSenderRole.driver : ChatSenderRole.customer;

/// `osm` = geometri asli OpenStreetMap; `fallback` = garis lurus saat penyedia rute gagal.
enum RouteProvider { osm, fallback }

RouteProvider routeProviderFromWire(String value) =>
    value == 'osm' ? RouteProvider.osm : RouteProvider.fallback;

String routeProviderToWire(RouteProvider provider) =>
    provider == RouteProvider.osm ? 'osm' : 'fallback';

@freezed
abstract class Driver with _$Driver {
  const factory Driver({
    required String id,
    required String name,
    required double rating,
    required String vehicleName,
    required String plateNumber,
    required LocationPoint currentLocation,
  }) = _Driver;

  factory Driver.fromJson(Map<String, dynamic> json) => _$DriverFromJson(json);
}

@freezed
abstract class Order with _$Order {
  const factory Order({
    required String id,
    required OrderStatus status,
    required LocationPoint pickup,
    required LocationPoint destination,
    required FareEstimate fare,
    required PaymentMethod paymentMethod,
    Driver? driver,
  }) = _Order;

  factory Order.fromJson(Map<String, dynamic> json) => _$OrderFromJson(json);
}

@freezed
abstract class Voucher with _$Voucher {
  const factory Voucher({
    required String id,
    required String code,
    required String description,
    required int discount,
    required bool available,
    DateTime? expiresAt,
    int? minTransaction,
  }) = _Voucher;

  factory Voucher.fromJson(Map<String, dynamic> json) =>
      _$VoucherFromJson(json);
}
