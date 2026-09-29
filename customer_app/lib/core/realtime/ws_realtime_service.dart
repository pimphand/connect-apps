import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../app/config/app_config.dart';
import '../models/api_models.dart';
import '../repositories/booking_repository.dart';
import 'mock_realtime_service.dart';
import 'realtime_service.dart';

/// Klien kanal WebSocket order (Durable Object).
///
/// Kontrak lengkap: `docs/realtime_channel.md`. Yang penting di sisi klien:
///
/// 1. Tiket hanya hidup 60 detik → ambil tiket baru setiap kali menyambung ulang.
/// 2. Kirim `{"type":"ping"}` setiap `heartbeat_seconds` agar tidak diputus edge.
/// 3. Kanal **tidak** menyimpan riwayat → layar wajib mengambil snapshot `track`
///    dulu, baru menerapkan event.
/// 4. Gagal menyambung bukan keadaan darurat: reconnect dengan backoff, dan begitu
///    tersambung lagi layar mengambil satu snapshot `track` untuk menutup event yang
///    terlewat (lihat `OrderTrackingController`) — tidak ada polling sama sekali.
class WebSocketRealtimeService implements RealtimeService {
  WebSocketRealtimeService({
    required this.ticketLoader,
    this.protocolVersion = AppConfig.supportedChannelProtocolVersion,
  });

  /// Biasanya `BookingRepository.getChannelTicket`.
  final Future<ApiChannelTicket> Function(String orderId) ticketLoader;
  final int protocolVersion;

  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _retryTimer;
  String? _orderId;
  int _attempt = 0;
  int _heartbeatSeconds = 30;
  bool _closedByUs = false;
  bool _disposed = false;
  RealtimeConnectionState _state = RealtimeConnectionState.idle;

  static const _baseRetryDelay = Duration(seconds: 1);
  static const _maxRetryDelay = Duration(seconds: 15);

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => _state;

  @override
  Future<void> subscribeToOrder(String orderId) async {
    await disconnect();
    if (_disposed) return;

    _orderId = orderId;
    _attempt = 0;
    await _connect();
  }

  Future<void> _connect() async {
    final orderId = _orderId;
    if (orderId == null || _disposed) return;

    _emitState(
      _attempt == 0 ? RealtimeConnectionState.connecting : RealtimeConnectionState.reconnecting,
    );

    final ApiChannelTicket ticket;
    try {
      ticket = await ticketLoader(orderId);
    } catch (_) {
      // Tiket gagal diambil (offline/401/404) → coba lagi nanti.
      _scheduleReconnect();
      return;
    }

    if (ticket.protocolVersion != protocolVersion) {
      _events.add(
        ChannelErrorEvent(orderId: orderId, code: 'UNSUPPORTED_PROTOCOL_VERSION'),
      );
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
    final event = parseChannelPayload(payload);
    if (event == null) return;

    if (event is ChannelReadyEvent) {
      _attempt = 0;
      _startHeartbeat();
      _emitState(RealtimeConnectionState.connected);
    }

    // `ready`/`pong`/`error` tidak perlu sampai ke layar.
    if (event is! ChannelPongEvent) _events.add(event);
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
    if (_disposed || _orderId == null) return;

    _emitState(RealtimeConnectionState.reconnecting);

    // Backoff eksponensial dibatasi 15 detik: cukup cepat untuk order yang berjalan,
    // cukup sopan untuk server yang sedang bermasalah.
    final multiplier = 1 << _attempt.clamp(0, 4);
    final delay = _baseRetryDelay * multiplier > _maxRetryDelay
        ? _maxRetryDelay
        : _baseRetryDelay * multiplier;
    _attempt++;

    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (_disposed || _orderId == null) return;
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
    await _connection.close();
  }
}

/// Membuat layanan realtime **per pemakai**.
///
/// Sengaja tidak satu instance global: setiap layar pelacakan memiliki siklus
/// hidupnya sendiri, sehingga menutup satu layar tidak ikut memutus socket layar lain
/// (mis. saat berpindah dari layar "mencari driver" ke layar pelacakan).
final realtimeServiceFactoryProvider = Provider<RealtimeService Function()>((ref) {
  if (AppConfig.useMockRepository) return MockRealtimeService.new;

  final repository = ref.watch(bookingRepositoryProvider);
  return () => WebSocketRealtimeService(ticketLoader: repository.getChannelTicket);
});
