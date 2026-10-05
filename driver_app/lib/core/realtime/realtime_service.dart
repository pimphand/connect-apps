import 'dart:convert';

import '../models/api_models.dart';
import '../models/driver_models.dart';
import '../models/models.dart';

/// Status koneksi kanal realtime — dipakai layar untuk menampilkan
/// "menyambung ulang" tanpa kehilangan state order.
enum RealtimeConnectionState { idle, connecting, connected, reconnecting, disconnected }

/// Event yang dikirim Durable Object order ke socket
/// (lihat `docs/realtime_channel.md`).
sealed class OrderChannelEvent {
  const OrderChannelEvent({required this.orderId});

  final String orderId;
}

/// Dikirim sekali setelah socket diterima: versi protokol + peran klien.
final class ChannelReadyEvent extends OrderChannelEvent {
  const ChannelReadyEvent({
    required super.orderId,
    required this.protocolVersion,
    required this.role,
    required this.heartbeatSeconds,
  });

  final int protocolVersion;
  final String role;
  final int heartbeatSeconds;
}

final class ChannelOrderStatusEvent extends OrderChannelEvent {
  const ChannelOrderStatusEvent({required super.orderId, required this.status});

  final OrderStatus status;
}

/// Posisi driver baru + rute/progres — bentuknya identik dengan snapshot `track`,
/// jadi satu model dipakai untuk kedua jalur (event dan snapshot).
final class ChannelDriverLocationEvent extends OrderChannelEvent {
  const ChannelDriverLocationEvent({
    required super.orderId,
    required this.status,
    this.driverLocation,
    this.route,
    this.progress,
  });

  final OrderStatus status;
  final ApiDriverLocation? driverLocation;
  final ApiRoute? route;
  final ApiRouteProgress? progress;
}

/// Pesan chat baru di percakapan order (penumpang ↔ driver).
///
/// Payloadnya memuat pesan lengkapnya, termasuk `sender_name`, jadi layar chat tidak perlu
/// memanggil ulang daftar pesan untuk menampilkannya. Pengirim juga menerima event miliknya
/// sendiri (kanal tidak punya konsep "kecuali pengirim") — buang duplikatnya berdasarkan
/// `message.id`, karena pesan yang sama sudah datang sebagai respons `POST`.
final class ChannelChatMessageEvent extends OrderChannelEvent {
  const ChannelChatMessageEvent({required super.orderId, required this.message});

  final ApiChatMessage message;
}

/// Lawan bicara membuka layar chatnya — dipakai untuk mengubah centang jadi "dibaca".
///
/// Hanya satu event per pembacaan (bukan satu per pesan): `lastReadMessageId` adalah pesan
/// terbaru yang dibaca, jadi tandai semua pesanmu sampai id itu.
final class ChannelChatReadEvent extends OrderChannelEvent {
  const ChannelChatReadEvent({
    required super.orderId,
    required this.reader,
    required this.lastReadMessageId,
    this.readAt,
  });

  /// Peran yang **membaca**, bukan yang menerima.
  final ChatSenderRole reader;
  final String lastReadMessageId;
  final DateTime? readAt;
}

final class ChannelPongEvent extends OrderChannelEvent {
  const ChannelPongEvent({required super.orderId});
}

final class ChannelErrorEvent extends OrderChannelEvent {
  const ChannelErrorEvent({required super.orderId, required this.code});

  final String code;
}

/// Event dari kanal **feed tawaran** driver (`docs/realtime_channel.md` §2.2b).
///
/// Kanal ini sengaja bertipe sendiri, bukan turunan [OrderChannelEvent]: kanal order melekat
/// pada satu perjalanan (karenanya membawa `orderId`), sedangkan feed tawaran melekat pada
/// seorang driver dan tidak punya order sampai ada kartu masuk. Menggabungkannya akan
/// memaksa `orderId` palsu di setiap event feed.
sealed class DriverFeedEvent {
  const DriverFeedEvent();
}

/// Order baru di sekitar driver — kartunya ikut dikirim, jadi layar tidak perlu memanggil
/// `GET /driver/orders/available` lagi untuk menampilkannya.
final class OfferAvailableEvent extends DriverFeedEvent {
  const OfferAvailableEvent(this.offer);

  final DriverOffer offer;
}

/// Order sudah tidak bisa diambil (diambil driver lain atau dibatalkan penumpang).
final class OfferRemovedEvent extends DriverFeedEvent {
  const OfferRemovedEvent(this.orderId);

  final String orderId;
}

/// Server mematikan sendiri status Online driver ini — saat ini satu-satunya sebabnya saldo
/// dompet jatuh di bawah batas setelah perjalanan selesai.
///
/// Saldo dan batasnya ikut dikirim supaya layar bisa menjelaskan alasannya, bukan sekadar
/// mengubah sakelar menjadi Offline tanpa keterangan.
final class ForcedOfflineEvent extends DriverFeedEvent {
  const ForcedOfflineEvent({required this.balance, required this.minBalance});

  final int balance;
  final int minBalance;
}

/// Payload kanal feed → event; `null` = tipe yang tidak dikenal (diabaikan, bukan crash).
///
/// Order dengan layanan yang tidak dikenal mengembalikan `null`. Server sudah menyaring
/// penawaran per jenis kendaraan driver, jadi apa pun yang sampai ke kanal ini layak
/// ditampilkan.
DriverFeedEvent? parseDriverFeedEvent(Map<String, dynamic> json) {
  switch (json['type']) {
    case 'order.available':
      final offer = json['offer'];
      if (offer is! Map) return null;

      final parsed = DriverOffer.fromChannelJson(Map<String, dynamic>.from(offer));
      return parsed.isSupportedService ? OfferAvailableEvent(parsed) : null;

    case 'order.removed':
      return OfferRemovedEvent('${json['order_id'] ?? ''}');

    case 'driver.offline':
      return ForcedOfflineEvent(
        balance: parseIntValue(json['balance']),
        minBalance: parseIntValue(json['min_balance']),
      );

    default:
      return null;
  }
}

/// Payload JSON mentah → event feed; `null` bila bukan JSON objek.
DriverFeedEvent? parseDriverFeedPayload(Object? payload) {
  if (payload is! String) return null;

  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return null;
    return parseDriverFeedEvent(Map<String, dynamic>.from(decoded));
  } on FormatException {
    return null;
  }
}

/// `true` bila pesan ini adalah `ready` — satu-satunya pesan yang bentuknya sama di kanal
/// order maupun feed, dan yang menandakan handshake selesai.
bool isChannelReadyPayload(Object? payload) {
  if (payload is! String) return false;

  try {
    final decoded = jsonDecode(payload);
    return decoded is Map && decoded['type'] == 'ready';
  } on FormatException {
    return false;
  }
}

/// Menerjemahkan payload JSON kanal menjadi event bertipe.
/// `null` = tipe yang tidak dikenal versi protokol ini (diabaikan, bukan crash).
OrderChannelEvent? parseChannelEvent(Map<String, dynamic> json) {
  final type = json['type'];
  final orderId = '${json['order_id'] ?? ''}';

  switch (type) {
    case 'ready':
      return ChannelReadyEvent(
        orderId: orderId,
        protocolVersion: (json['protocol_version'] as num?)?.toInt() ?? 0,
        role: '${json['role'] ?? ''}',
        heartbeatSeconds: (json['heartbeat_seconds'] as num?)?.toInt() ?? 30,
      );

    case 'order.status':
      return ChannelOrderStatusEvent(
        orderId: orderId,
        status: orderStatusFromWire('${json['status']}'),
      );

    case 'driver.location':
      final location = json['driver_location'];
      final route = json['route'];
      final progress = json['progress'];

      final status = orderStatusFromWire('${json['status']}');

      return ChannelDriverLocationEvent(
        orderId: orderId,
        status: status,
        driverLocation: location is Map
            ? ApiDriverLocation.fromJson(Map<String, dynamic>.from(location))
            : null,
        route: route is Map ? _routeSummary(Map<String, dynamic>.from(route), orderId, status) : null,
        progress: progress is Map
            ? ApiRouteProgress.fromJson(Map<String, dynamic>.from(progress))
            : null,
      );

    case 'chat.message':
      final message = _chatMessage(json['message']);
      // Event yang tidak bisa dibaca diperlakukan sama seperti tipe tak dikenal:
      // diabaikan. Parser kanal tidak boleh menjatuhkan socket hanya karena satu pesan
      // berbentuk baru (versi server lebih baru dari aplikasi).
      if (message == null) return null;

      return ChannelChatMessageEvent(orderId: orderId, message: message);

    case 'chat.read':
      return ChannelChatReadEvent(
        orderId: orderId,
        reader: chatSenderRoleFromWire('${json['reader']}'),
        lastReadMessageId: '${json['last_read_message_id'] ?? ''}',
        readAt: json['read_at'] is String
            ? DateTime.tryParse(json['read_at'] as String)
            : null,
      );

    case 'pong':
      return ChannelPongEvent(orderId: orderId);

    case 'error':
      return ChannelErrorEvent(orderId: orderId, code: '${json['code'] ?? 'UNKNOWN'}');

    default:
      return null;
  }
}

/// Rute ringkas dari event realtime.
///
/// Kontraknya (`ChannelRouteSummary` di backend) **tidak** memuat `order_id`,
/// `status`, maupun geometri — geometri tetap milik snapshot `GET /orders/{id}/track`.
/// Parser ini sengaja defensif supaya versi wire yang lebih lama/baru tidak
/// menjatuhkan aplikasi, hanya mengabaikan bagian yang tidak dikenal.
ApiRoute _routeSummary(Map<String, dynamic> json, String orderId, OrderStatus status) {
  return ApiRoute(
    orderId: orderId,
    status: status,
    leg: routeLegFromWire('${json['leg'] ?? 'trip'}'),
    label: '${json['label'] ?? ''}',
    provider: routeProviderFromWire('${json['provider'] ?? 'osm'}'),
    origin: _point(json['origin']),
    destination: _point(json['destination']),
    distanceMeters: (json['distance_meters'] as num?)?.toInt() ?? 0,
    durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
    cached: json['cached'] == true,
    computedAt: json['computed_at'] is String
        ? DateTime.tryParse(json['computed_at'] as String)
        : null,
  );
}

/// Pesan chat dari payload event; `null` bila bentuknya tidak dikenali.
ApiChatMessage? _chatMessage(dynamic value) {
  if (value is! Map) return null;

  try {
    return ApiChatMessage.fromJson(Map<String, dynamic>.from(value));
  } catch (_) {
    return null;
  }
}

ApiRoutePoint _point(dynamic value) {
  if (value is! Map) return const ApiRoutePoint(lat: 0, lng: 0);

  final map = Map<String, dynamic>.from(value);
  return ApiRoutePoint(
    lat: (map['lat'] as num?)?.toDouble() ?? 0,
    lng: (map['lng'] as num?)?.toDouble() ?? 0,
  );
}

/// Payload JSON → event; `null` bila bukan JSON objek.
OrderChannelEvent? parseChannelPayload(Object? payload) {
  if (payload is! String) return null;

  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return null;
    return parseChannelEvent(Map<String, dynamic>.from(decoded));
  } on FormatException {
    return null;
  }
}

/// Abstraksi kanal realtime: implementasi produksi memakai WebSocket
/// ([RealtimeService] di `ws_realtime_service.dart`), versi mock untuk dev offline.
abstract class RealtimeService {
  Stream<OrderChannelEvent> get events;

  /// Event kanal feed tawaran. Kosong untuk layanan yang dibuat dalam mode kanal order —
  /// satu kelas layanan melayani satu kanal, jadi penyimak tidak perlu menyaring.
  Stream<DriverFeedEvent> get offerEvents;

  Stream<RealtimeConnectionState> get connectionState;

  RealtimeConnectionState get state;

  /// Menyambung ke kanal order ini (tiket diambil ulang dari server).
  ///
  /// Sengaja terpisah dari [subscribeToDriverOffers] alih-alih satu `subscribe(path)`:
  /// kedua kanal memakai endpoint tiket yang berbeda, dan pemisahan ini membuat pemanggil
  /// tidak mungkin salah menyambung ke kanal yang bukan miliknya.
  Future<void> subscribeToOrder(String orderId);

  /// Menyambung ke kanal **feed tawaran** milik driver yang sedang masuk.
  Future<void> subscribeToDriverOffers();

  Future<void> disconnect();

  /// Menutup socket dan stream; dipanggil pemilik layanan saat layarnya dibuang.
  Future<void> dispose();
}
