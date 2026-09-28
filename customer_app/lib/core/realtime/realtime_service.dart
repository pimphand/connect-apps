import 'dart:async';

/// Events pushed to the client for a live order.
enum RealtimeEventType {
  orderCreated,
  searchingDriver,
  driverAssigned,
  driverLocationUpdated,
  orderCancelled,
  orderCompleted,
  reconnecting,
  connected,
  disconnected,
}

class RealtimeEvent {
  const RealtimeEvent(this.type, {this.data});

  final RealtimeEventType type;
  final Map<String, dynamic>? data;
}

/// Abstraction over WebSocket / Socket.IO / polling.
abstract class RealtimeService {
  Stream<RealtimeEvent> get events;

  Future<void> connect();

  Future<void> subscribeToOrder(String orderId);

  Future<void> disconnect();
}
