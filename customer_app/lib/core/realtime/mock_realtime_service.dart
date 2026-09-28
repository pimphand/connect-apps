import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import 'realtime_service.dart';

/// Development-only mock realtime channel that simulates:
/// searching → driver assigned → driver location updates.
/// Replace with a real WebSocket/Socket.IO implementation.
class MockRealtimeService implements RealtimeService {
  final _controller = StreamController<RealtimeEvent>.broadcast();
  Timer? _timer;
  String? _orderId;
  bool _connected = false;

  @override
  Stream<RealtimeEvent> get events => _controller.stream;

  @override
  Future<void> connect() async {
    if (_connected) return;
    _connected = true;
    _controller.add(const RealtimeEvent(RealtimeEventType.connected));
  }

  @override
  Future<void> subscribeToOrder(String orderId) async {
    await connect();
    _orderId = orderId;
    _timer?.cancel();

    // Simulate: searching → driver assigned (after ~4s) → location updates.
    _controller.add(
      RealtimeEvent(
        RealtimeEventType.searchingDriver,
        data: {'orderId': orderId},
      ),
    );

    _timer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      _controller.add(
        RealtimeEvent(
          RealtimeEventType.driverLocationUpdated,
          data: {
            'orderId': orderId,
            'lat': -6.2088 + (math.Random().nextDouble() - 0.5) * 0.001,
            'lng': 106.8456 + (math.Random().nextDouble() - 0.5) * 0.001,
          },
        ),
      );
    });

    Timer(const Duration(seconds: 4), () {
      if (!_connected || _orderId != orderId) return;
      _controller.add(
        RealtimeEvent(
          RealtimeEventType.driverAssigned,
          data: {
            'orderId': orderId,
            'driverId': 'DRV-001',
            'name': 'Budi Santoso',
            'rating': 4.9,
            'vehicleName': 'Honda Vario 125',
            'plateNumber': 'B 1234 XYZ',
          },
        ),
      );
    });
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _timer?.cancel();
    _orderId = null;
    _controller.add(const RealtimeEvent(RealtimeEventType.disconnected));
  }
}

final realtimeServiceProvider = Provider<RealtimeService>((ref) {
  if (AppConfig.useMockRepository) return MockRealtimeService();
  return MockRealtimeService(); // TODO: inject real WebSocket client.
});
