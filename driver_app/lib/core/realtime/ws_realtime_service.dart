import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../app/config/app_config.dart';
import '../models/api_models.dart';
import '../repositories/driver_repository.dart';
import 'realtime_service.dart';

/// Kanal mana yang dilayani satu instance layanan.
///
/// Satu kelas, dua pemakaian — bukan dua kelas yang menyalin logika ping/backoff. Yang
/// berbeda hanya endpoint tiketnya dan cara membaca payload (`parseChannelPayload` vs
/// `parseDriverFeedPayload`); sisanya (heartbeat, backoff, siklus putus-sambung) identik dan
/// justru **harus** identik supaya perbaikan pada satu kanal tidak tertinggal di kanal lain.
enum RealtimeChannelKind { order, driverOffers }

/// Klien kanal WebSocket (Durable Object).
///
/// Kontrak lengkap: `docs/realtime_channel.md`. Yang penting di sisi klien:
///
/// 1. Tiket hanya hidup 60 detik → ambil tiket baru setiap kali menyambung ulang.
/// 2. Kirim `{"type":"ping"}` setiap `heartbeat_seconds` agar tidak diputus edge.
/// 3. Kanal **tidak** menyimpan riwayat → layar wajib mengambil snapshot dulu
///    (`/orders/{id}/route` untuk order, `/driver/orders/available` untuk feed), baru
///    menerapkan event. Snapshot setelah tersambung itulah pengganti polling.
/// 4. Gagal menyambung bukan keadaan darurat: reconnect dengan backoff, dan begitu
///    tersambung lagi layar mengambil satu snapshot untuk menutup event yang terlewat.
class WebSocketRealtimeService implements RealtimeService {
  WebSocketRealtimeService({
    required this.kind,
    required this.loadTicket,
    this.protocolVersion = AppConfig.supportedChannelProtocolVersion,
  });

  final RealtimeChannelKind kind;

  /// Mengambil tiket segar; biasanya `DriverRepository.getOrderChannelTicket` atau
  /// `getDriverOffersTicket`. Dipanggil **setiap** percobaan sambung, tidak pernah di-cache.
  final Future<ApiChannelTicket> Function() loadTicket;
  final int protocolVersion;

  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _offerEvents = StreamController<DriverFeedEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _retryTimer;

  /// Identitas kanal: id order untuk [RealtimeChannelKind.order], `null` untuk feed
  /// (kanal feed melekat pada driver di dalam tiket, bukan pada apa pun di URL).
  String? _orderId;
  bool _subscribed = false;

  int _attempt = 0;
  int _heartbeatSeconds = 30;
  bool _closedByUs = false;
  bool _disposed = false;
  RealtimeConnectionState _state = RealtimeConnectionState.idle;

  static const _baseRetryDelay = Duration(seconds: 1);
  static const _maxRetryDelay = Duration(seconds: 30);

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<DriverFeedEvent> get offerEvents => _offerEvents.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => _state;

  @override
  Future<void> subscribeToOrder(String orderId) async {
    if (kind != RealtimeChannelKind.order) return;

    _orderId = orderId;
    await _restart();
  }

  @override
  Future<void> subscribeToDriverOffers() async {
    if (kind != RealtimeChannelKind.driverOffers) return;

    await _restart();
  }

  Future<void> _restart() async {
    await disconnect();
    if (_disposed) return;

    _subscribed = true;
    _attempt = 0;
    await _connect();
  }

  Future<void> _connect() async {
    if (!_subscribed || _disposed) return;

    _emitState(
      _attempt == 0 ? RealtimeConnectionState.connecting : RealtimeConnectionState.reconnecting,
    );

    final ApiChannelTicket ticket;
    try {
      ticket = await loadTicket();
    } catch (_) {
      // Tiket gagal diambil (offline/401/404) → coba lagi nanti. Bukan error fatal:
      // kanal memang opsional untuk sekadar menampilkan layar.
      _scheduleReconnect();
      return;
    }

    if (ticket.protocolVersion != protocolVersion) {
      _addError('UNSUPPORTED_PROTOCOL_VERSION');
      _emitState(RealtimeConnectionState.disconnected);
      return;
    }

    _heartbeatSeconds = ticket.heartbeatSeconds;

    try {
      final uri = Uri.parse(
        ticket.url,
      ).replace(queryParameters: {ticket.ticketQueryParam: ticket.ticket});
      final channel = WebSocketChannel.connect(uri);
      _closedByUs = false;
      _channel = channel;
      _subscription = channel.stream.listen(
        _onData,
        onError: (_) => _onClosed(),
        onDone: _onClosed,
        cancelOnError: false,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onData(dynamic payload) {
    // `ready` bentuknya sama di kedua kanal dan selalu datang lebih dulu; ia yang menandakan
    // handshake selesai, jadi harus diperiksa sebelum parser khusus kanal.
    if (isChannelReadyPayload(payload)) {
      _attempt = 0;
      _startHeartbeat();
      _emitState(RealtimeConnectionState.connected);
    }

    if (kind == RealtimeChannelKind.order) {
      final event = parseChannelPayload(payload);
      if (event == null) return;

      // `ready`/`pong`/`error` tidak perlu sampai ke layar (pong sudah ditangani heartbeat;
      // error diteruskan sebagai event supaya layar bisa menampilkannya).
      if (event is! ChannelReadyEvent && event is! ChannelPongEvent) _events.add(event);
      return;
    }

    final event = parseDriverFeedPayload(payload);
    if (event != null) _offerEvents.add(event);
  }

  void _addError(String code) {
    if (kind == RealtimeChannelKind.order) {
      _events.add(ChannelErrorEvent(orderId: _orderId ?? '', code: code));
    }
  }

  void _onClosed() {
    _pingTimer?.cancel();
    _subscription?.cancel();
    _subscription = null;
    _channel = null;

    if (_closedByUs || _disposed) return;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || !_subscribed) return;

    _emitState(RealtimeConnectionState.reconnecting);

    // Backoff eksponensial dibatasi 30 detik (aturan §3.4 `docs/realtime_channel.md`):
    // cukup cepat untuk order yang berjalan, cukup sopan untuk server yang sedang bermasalah.
    final multiplier = 1 << _attempt.clamp(0, 5);
    final delay = _baseRetryDelay * multiplier > _maxRetryDelay
        ? _maxRetryDelay
        : _baseRetryDelay * multiplier;
    _attempt++;

    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (_disposed || !_subscribed) return;
      _connect();
    });
  }

  void _startHeartbeat() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(Duration(seconds: _heartbeatSeconds), (_) {
      final sink = _channel?.sink;
      if (sink == null) return;
      try {
        sink.add(jsonEncode({'type': 'ping'}));
      } catch (_) {
        _onClosed();
      }
    });
  }

  void _emitState(RealtimeConnectionState state) {
    _state = state;
    if (!_connection.isClosed) _connection.add(state);
  }

  @override
  Future<void> disconnect() async {
    _closedByUs = true;
    _subscribed = false;
    _retryTimer?.cancel();
    _pingTimer?.cancel();

    await _subscription?.cancel();
    _subscription = null;

    final channel = _channel;
    _channel = null;
    if (channel != null) {
      try {
        await channel.sink.close();
      } catch (_) {
        // Socket memang sudah mati; tidak ada yang perlu dilakukan.
      }
    }

    _orderId = null;
    _attempt = 0;
    _emitState(RealtimeConnectionState.disconnected);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _events.close();
    await _offerEvents.close();
    await _connection.close();
  }
}

/// **Satu socket kanal order per order**, dipakai bersama layar order aktif dan layar chat.
///
/// Kanal ini milik order, bukan milik layar: layar chat dibuka **di atas** layar order aktif,
/// dan keduanya memakai kanal yang sama. Kalau setiap layar membuat soketnya sendiri, satu
/// percakapan akan menghasilkan dua koneksi ke Durable Object yang sama — `ready` dua kali,
/// pesan dan posisi terkirim dua kali. Karena itu kepemilikannya di sini: dibuat sekali per
/// order, ditutup saat konsumen terakhirnya dibuang.
final orderRealtimeProvider = Provider.autoDispose.family<RealtimeService, String>((ref, orderId) {
  final repository = ref.watch(driverRepositoryProvider);

  final service = WebSocketRealtimeService(
    kind: RealtimeChannelKind.order,
    loadTicket: () => repository.getOrderChannelTicket(orderId),
  );

  unawaited(service.subscribeToOrder(orderId));
  ref.onDispose(() => unawaited(service.dispose()));

  return service;
});

/// Kanal **feed tawaran** — satu kanal per driver (kunci DO-nya diturunkan server dari id di
/// dalam tiket, jadi driver tidak mungkin menyimak tawaran driver lain).
///
/// Hidup hanya selama beranda memantau tawaran (Online & tanpa order aktif), sehingga driver
/// yang Offline tidak menahan koneksi ke Durable Object.
final driverOffersRealtimeProvider = Provider.autoDispose<RealtimeService>((ref) {
  final repository = ref.watch(driverRepositoryProvider);

  final service = WebSocketRealtimeService(
    kind: RealtimeChannelKind.driverOffers,
    loadTicket: repository.getDriverOffersTicket,
  );

  unawaited(service.subscribeToDriverOffers());
  ref.onDispose(() => unawaited(service.dispose()));

  return service;
});
