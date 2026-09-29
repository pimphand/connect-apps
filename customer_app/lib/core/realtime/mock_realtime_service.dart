import 'dart:async';
import 'dart:math' as math;

import '../models/api_models.dart';
import '../models/models.dart';
import 'realtime_service.dart';

/// Kanal tiruan untuk `--dart-define=USE_MOCK_REPOSITORY=true`.
///
/// Menirukan urutan yang sama dengan server: `ready` → `order.status`
/// (driver_assigned → driver_arriving → trip_started) → `driver.location`
/// yang bergerak dari titik jemput ke tujuan.
class MockRealtimeService implements RealtimeService {
  MockRealtimeService({
    this.start = const ApiRoutePoint(lat: -6.9175, lng: 107.6191),
    this.end = const ApiRoutePoint(lat: -6.9271, lng: 107.6330),
  });

  final ApiRoutePoint start;
  final ApiRoutePoint end;

  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  Timer? _ticker;
  String? _orderId;
  int _tick = 0;
  RealtimeConnectionState _state = RealtimeConnectionState.idle;

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => _state;

  @override
  Future<void> subscribeToOrder(String orderId) async {
    await disconnect();
    _orderId = orderId;
    _tick = 0;
    _emitState(RealtimeConnectionState.connected);

    _events.add(
      ChannelReadyEvent(
        orderId: orderId,
        protocolVersion: 1,
        role: 'customer',
        heartbeatSeconds: 30,
      ),
    );

    if (_orderId != orderId) return;

    Timer(const Duration(seconds: 3), () {
      if (_orderId != orderId) return;
      _events.add(
        ChannelOrderStatusEvent(orderId: orderId, status: OrderStatus.driverAssigned),
      );
    });

    _ticker = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (_orderId != orderId) return;

      _tick++;
      final ratio = math.min<double>(1, _tick / 12);
      final position = ApiRoutePoint(
        lat: start.lat + (end.lat - start.lat) * ratio,
        lng: start.lng + (end.lng - start.lng) * ratio,
      );

      _events.add(
        ChannelDriverLocationEvent(
          orderId: orderId,
          status: ratio >= 1 ? OrderStatus.tripStarted : OrderStatus.driverArriving,
          driverLocation: ApiDriverLocation(
            lat: position.lat,
            lng: position.lng,
            updatedAt: DateTime.now(),
          ),
          route: ApiRoute(
            orderId: orderId,
            status: OrderStatus.driverArriving,
            leg: RouteLeg.pickup,
            label: 'Menuju titik jemput',
            origin: start,
            destination: end,
            distanceMeters: 2400,
            durationSeconds: 480,
            computedAt: DateTime.now(),
          ),
          progress: ApiRouteProgress(
            index: (ratio * 20).round(),
            snapped: position,
            traveledMeters: (2400 * ratio).round(),
            remainingMeters: (2400 * (1 - ratio)).round(),
            ratio: ratio,
            bearingDegrees: 45,
            etaSeconds: (480 * (1 - ratio)).round(),
          ),
        ),
      );
    });
  }

  void _emitState(RealtimeConnectionState state) {
    _state = state;
    if (!_connection.isClosed) _connection.add(state);
  }

  @override
  Future<void> disconnect() async {
    _ticker?.cancel();
    _ticker = null;
    _orderId = null;
    _emitState(RealtimeConnectionState.disconnected);
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _events.close();
    await _connection.close();
  }
}
