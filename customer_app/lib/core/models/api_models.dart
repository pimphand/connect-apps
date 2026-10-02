import 'package:freezed_annotation/freezed_annotation.dart';

import 'models.dart';

part 'api_models.freezed.dart';
part 'api_models.g.dart';

/// Model DTO yang **persis** mengikuti kontrak `/api/v1`
/// (`admin_api/src/server/dto.ts`). Nama field Dart camelCase, di JSON snake_case
/// berkat `field_rename: snake` di `build.yaml`.
///
/// Aturan proyek: widget tidak pernah membaca `Map` mentah — semua respons melewati
/// model ini supaya perubahan kontrak ketahuan saat kompilasi.

/// Konverter status order dua arah (kabel ↔ enum app).
class OrderStatusConverter implements JsonConverter<OrderStatus, String> {
  const OrderStatusConverter();

  @override
  OrderStatus fromJson(String json) => orderStatusFromWire(json);

  @override
  String toJson(OrderStatus object) => orderStatusToWire(object);
}

class ChatSenderRoleConverter implements JsonConverter<ChatSenderRole, String> {
  const ChatSenderRoleConverter();

  @override
  ChatSenderRole fromJson(String json) => chatSenderRoleFromWire(json);

  @override
  String toJson(ChatSenderRole object) => chatSenderRoleToWire(object);
}

class RouteLegConverter implements JsonConverter<RouteLeg, String> {
  const RouteLegConverter();

  @override
  RouteLeg fromJson(String json) => routeLegFromWire(json);

  @override
  String toJson(RouteLeg object) => routeLegToWire(object);
}

class RouteProviderConverter implements JsonConverter<RouteProvider, String> {
  const RouteProviderConverter();

  @override
  RouteProvider fromJson(String json) => routeProviderFromWire(json);

  @override
  String toJson(RouteProvider object) => routeProviderToWire(object);
}

@freezed
abstract class ApiLocation with _$ApiLocation {
  const factory ApiLocation({
    required String address,
    required double lat,
    required double lng,
  }) = _ApiLocation;

  factory ApiLocation.fromJson(Map<String, dynamic> json) => _$ApiLocationFromJson(json);
}

@freezed
abstract class ApiCustomerProfile with _$ApiCustomerProfile {
  const factory ApiCustomerProfile({
    required String id,
    required String name,
    required String email,
    required String phone,
    required String status,
    @Default(0) int balance,
    DateTime? createdAt,
  }) = _ApiCustomerProfile;

  factory ApiCustomerProfile.fromJson(Map<String, dynamic> json) =>
      _$ApiCustomerProfileFromJson(json);
}

/// Respons `POST /api/v1/auth/login` dan `register`.
@freezed
abstract class ApiAuthSession with _$ApiAuthSession {
  const factory ApiAuthSession({
    required ApiCustomerProfile user,
    required String accessToken,
    required String refreshToken,
    required int expiresIn,
  }) = _ApiAuthSession;

  factory ApiAuthSession.fromJson(Map<String, dynamic> json) => _$ApiAuthSessionFromJson(json);
}

@freezed
abstract class ApiParty with _$ApiParty {
  const factory ApiParty({required String id, required String name, String? phone}) = _ApiParty;

  factory ApiParty.fromJson(Map<String, dynamic> json) => _$ApiPartyFromJson(json);
}

@freezed
abstract class ApiDriverSummary with _$ApiDriverSummary {
  const factory ApiDriverSummary({
    required String id,
    required String name,
    @Default('') String phone,
    @Default('') String vehicleType,
    @Default('') String plateNumber,
    @Default('offline') String status,
    @Default(false) bool isOnline,
    /// Rata-rata penilaian; `null` = belum ada penilaian. Diformat lewat `formatRating`.
    double? rating,
    @Default(0) int ratingCount,
  }) = _ApiDriverSummary;

  factory ApiDriverSummary.fromJson(Map<String, dynamic> json) => _$ApiDriverSummaryFromJson(json);
}

@freezed
abstract class ApiCancelInfo with _$ApiCancelInfo {
  const factory ApiCancelInfo({String? reason, String? by, DateTime? at}) = _ApiCancelInfo;

  factory ApiCancelInfo.fromJson(Map<String, dynamic> json) => _$ApiCancelInfoFromJson(json);
}

@freezed
abstract class ApiOrderEvent with _$ApiOrderEvent {
  const factory ApiOrderEvent({
    required String id,
    @OrderStatusConverter() OrderStatus? fromStatus,
    @OrderStatusConverter() required OrderStatus toStatus,
    required String actorType,
    String? actorId,
    String? actorName,
    String? note,
    required DateTime createdAt,
  }) = _ApiOrderEvent;

  factory ApiOrderEvent.fromJson(Map<String, dynamic> json) => _$ApiOrderEventFromJson(json);
}

/// Penilaian penumpang untuk satu order (`docs/phase3_rating.md`).
///
/// `stars` selalu 1–5; `comment` opsional. Satu order hanya punya satu penilaian, jadi objek
/// ini hadir atau tidak — bukan daftar.
@freezed
abstract class ApiOrderRating with _$ApiOrderRating {
  const factory ApiOrderRating({
    required String orderId,
    required int stars,
    String? comment,
    DateTime? createdAt,
  }) = _ApiOrderRating;

  factory ApiOrderRating.fromJson(Map<String, dynamic> json) => _$ApiOrderRatingFromJson(json);
}

@freezed
abstract class ApiOrder with _$ApiOrder {
  const factory ApiOrder({
    required String id,
    required String code,
    @OrderStatusConverter() required OrderStatus status,
    required String serviceType,
    ApiParty? customer,
    ApiDriverSummary? driver,
    required ApiLocation pickup,
    required ApiLocation drop,
    @Default(0) int distanceMeters,
    @Default(0) int fare,
    @Default(0) int discount,
    @Default(0) int total,
    String? voucherCode,
    @Default('cash') String paymentMethod,
    /// Penilaian penumpang untuk order ini; `null` = belum dinilai.
    ApiOrderRating? rating,
    ApiCancelInfo? cancel,
    @OrderStatusConverter() @Default([]) List<OrderStatus> allowedNextStatuses,
    @Default(false) bool canCancel,
    DateTime? createdAt,
    DateTime? updatedAt,
    @Default([]) List<ApiOrderEvent> timeline,
  }) = _ApiOrder;

  factory ApiOrder.fromJson(Map<String, dynamic> json) => _$ApiOrderFromJson(json);
}

@freezed
abstract class ApiRoutePoint with _$ApiRoutePoint {
  const factory ApiRoutePoint({required double lat, required double lng}) = _ApiRoutePoint;

  factory ApiRoutePoint.fromJson(Map<String, dynamic> json) => _$ApiRoutePointFromJson(json);
}

/// GeoJSON LineString. `coordinates` memakai urutan `[lng, lat]`.
@freezed
abstract class ApiRouteGeometry with _$ApiRouteGeometry {
  const factory ApiRouteGeometry({
    @Default('LineString') String type,
    @Default([]) List<List<double>> coordinates,
  }) = _ApiRouteGeometry;

  factory ApiRouteGeometry.fromJson(Map<String, dynamic> json) => _$ApiRouteGeometryFromJson(json);
}

extension ApiRouteGeometryX on ApiRouteGeometry {
  /// Titik rute dari GeoJSON: `[lng, lat]` → [ApiRoutePoint].
  List<ApiRoutePoint> get points => coordinates
      .map((pair) => ApiRoutePoint(lat: pair[1], lng: pair[0]))
      .toList(growable: false);
}

@freezed
abstract class ApiRoute with _$ApiRoute {
  const factory ApiRoute({
    required String orderId,
    @OrderStatusConverter() required OrderStatus status,
    @RouteLegConverter() required RouteLeg leg,
    @Default('') String label,
    @RouteProviderConverter() @Default(RouteProvider.fallback) RouteProvider provider,
    required ApiRoutePoint origin,
    required ApiRoutePoint destination,
    @Default(0) int distanceMeters,
    @Default(0) int durationSeconds,
    DateTime? computedAt,
    @Default(false) bool cached,
    List<ApiRoutePoint>? points,
    ApiRouteGeometry? geometry,
  }) = _ApiRoute;

  factory ApiRoute.fromJson(Map<String, dynamic> json) => _$ApiRouteFromJson(json);
}

extension ApiRouteX on ApiRoute {
  /// Geometri rute untuk digambar di peta.
  ///
  /// `points` null saat snapshot berikutnya memakai `include_route=false`; geometri
  /// yang sudah dimiliki klien harus dipertahankan (lihat `docs/realtime_channel.md`).
  List<ApiRoutePoint> get polyline {
    final direct = points;
    if (direct != null && direct.isNotEmpty) return direct;
    final geo = geometry;
    if (geo != null && geo.coordinates.isNotEmpty) return geo.points;
    return const [];
  }
}

@freezed
abstract class ApiRouteProgress with _$ApiRouteProgress {
  const factory ApiRouteProgress({
    @Default(0) int index,
    required ApiRoutePoint snapped,
    @Default(0) int traveledMeters,
    @Default(0) int remainingMeters,
    @Default(0) double ratio,
    @Default(0) double bearingDegrees,
    @Default(0) int etaSeconds,
  }) = _ApiRouteProgress;

  factory ApiRouteProgress.fromJson(Map<String, dynamic> json) =>
      _$ApiRouteProgressFromJson(json);
}

@freezed
abstract class ApiDriverLocation with _$ApiDriverLocation {
  const factory ApiDriverLocation({
    required double lat,
    required double lng,
    DateTime? updatedAt,
  }) = _ApiDriverLocation;

  factory ApiDriverLocation.fromJson(Map<String, dynamic> json) =>
      _$ApiDriverLocationFromJson(json);
}

/// Cara klien menyambung ke kanal WebSocket order ini.
@freezed
abstract class ApiChannelInfo with _$ApiChannelInfo {
  const factory ApiChannelInfo({
    @Default('') String path,
    @Default('') String ticketPath,
    @Default('ticket') String ticketQueryParam,
    @Default('x-channel-ticket') String ticketHeader,
    @Default(1) int protocolVersion,
    @Default(30) int heartbeatSeconds,
  }) = _ApiChannelInfo;

  factory ApiChannelInfo.fromJson(Map<String, dynamic> json) => _$ApiChannelInfoFromJson(json);
}

/// Respons `POST /api/v1/orders/{id}/channel-ticket` — tiket berumur 60 detik.
@freezed
abstract class ApiChannelTicket with _$ApiChannelTicket {
  const factory ApiChannelTicket({
    required String url,
    required String ticket,
    @Default('x-channel-ticket') String ticketHeader,
    @Default('ticket') String ticketQueryParam,
    @Default(60) int expiresInSeconds,
    @Default(30) int heartbeatSeconds,
    @Default(1) int protocolVersion,
  }) = _ApiChannelTicket;

  factory ApiChannelTicket.fromJson(Map<String, dynamic> json) => _$ApiChannelTicketFromJson(json);
}

/// Satu pesan chat pada percakapan sebuah order
/// (`GET`/`POST /api/v1/orders/{id}/messages` — kontraknya di `docs/chat_api.md`).
///
/// Bentuknya **sama di tiga jalur** — respons `GET`, respons `POST`, dan payload event
/// `chat.message` di kanal — jadi satu model dipakai untuk semuanya (pola yang sama dengan
/// `ApiOrderTracking` untuk snapshot `track` + event `driver.location`).
///
/// `sender_role` dipakai untuk menentukan pesan sendiri vs pesan lawan bicara; `read_at`
/// terisi saat lawan bicara membuka layar chatnya ("dibaca").
@freezed
/// Lampiran gambar pada satu pesan chat.
///
/// `url` dihitung server, dan bentuknya bisa berbeda tergantung lingkungan: di produksi ia
/// menunjuk langsung ke bucket publik (dilayani CDN), sedangkan saat dev server mengembalikan
/// jalur relatif `/api/v1/...` karena objeknya baru ada di R2 lokal. Karena itu pemakaiannya
/// tidak boleh langsung `Image.network(url)` — ada `chatImageRequest` di
/// `features/chat/data/chat_data.dart` yang menyelesaikan dua bentuk itu.
@freezed
abstract class ApiChatImage with _$ApiChatImage {
  const factory ApiChatImage({
    required String url,
    @Default('') String mime,
    @Default(0) int width,
    @Default(0) int height,
    @Default(0) int bytes,
  }) = _ApiChatImage;

  factory ApiChatImage.fromJson(Map<String, dynamic> json) =>
      _$ApiChatImageFromJson(json);
}

@freezed
abstract class ApiChatMessage with _$ApiChatMessage {
  const factory ApiChatMessage({
    required String id,
    required String orderId,
    @ChatSenderRoleConverter() required ChatSenderRole senderRole,
    @Default('') String senderId,
    @Default('') String senderName,
    /// Isi teks; **kosong** untuk pesan gambar.
    required String body,
    /// Terisi hanya pada pesan gambar — lihat [ApiChatImage].
    ApiChatImage? image,
    DateTime? readAt,
    required DateTime createdAt,
  }) = _ApiChatMessage;

  factory ApiChatMessage.fromJson(Map<String, dynamic> json) =>
      _$ApiChatMessageFromJson(json);
}

/// Snapshot pelacakan: `GET /api/v1/orders/{id}/track`.
@freezed
abstract class ApiOrderTracking with _$ApiOrderTracking {
  const factory ApiOrderTracking({
    required String orderId,
    @OrderStatusConverter() required OrderStatus status,
    ApiDriverSummary? driver,
    ApiDriverLocation? driverLocation,
    ApiRoute? route,
    ApiRouteProgress? progress,
    ApiChannelInfo? channel,
  }) = _ApiOrderTracking;

  factory ApiOrderTracking.fromJson(Map<String, dynamic> json) =>
      _$ApiOrderTrackingFromJson(json);
}

@freezed
abstract class ApiPaymentMethod with _$ApiPaymentMethod {
  const factory ApiPaymentMethod({
    required String id,
    required String name,
    @Default('') String description,
    int? balance,
    @Default(true) bool available,
  }) = _ApiPaymentMethod;

  factory ApiPaymentMethod.fromJson(Map<String, dynamic> json) =>
      _$ApiPaymentMethodFromJson(json);
}

@freezed
abstract class ApiVoucher with _$ApiVoucher {
  const factory ApiVoucher({
    required String id,
    required String code,
    @Default('') String description,
    @Default('fixed') String type,
    @Default(0) int value,
    int? maxDiscount,
    @Default(0) int minFare,
    @Default(0) int quota,
    @Default(0) int usedCount,
    DateTime? startsAt,
    DateTime? endsAt,
    @Default(true) bool isActive,
    /// Diskon rupiah untuk tarif yang dikirim di `GET /vouchers/available?fare=`.
    /// `null` kalau pemanggilan tanpa tarif (layar Promo) — server memang tidak
    /// menghitung diskon sebelum tarifnya diketahui; tampilkan manfaat voucher
    /// apa adanya lewat `formatVoucherBenefit`.
    int? discount,
  }) = _ApiVoucher;

  factory ApiVoucher.fromJson(Map<String, dynamic> json) => _$ApiVoucherFromJson(json);
}

/// Respons `POST /api/v1/fare/estimate`.
@freezed
abstract class ApiFareEstimate with _$ApiFareEstimate {
  const factory ApiFareEstimate({
    @Default(0) int baseFare,
    @Default(0) int distanceFare,
    @Default(0) int subtotal,
    @Default(0) int platformFee,
    @Default(0) int discount,
    @Default(0) int total,
    @Default('ojek') String serviceType,
    @Default(0) int distanceMeters,
    @Default('IDR') String currency,
    String? voucherCode,
  }) = _ApiFareEstimate;

  factory ApiFareEstimate.fromJson(Map<String, dynamic> json) => _$ApiFareEstimateFromJson(json);
}
