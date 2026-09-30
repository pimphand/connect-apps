// Ikon motor di peta penumpang: dari mana posisinya datang dan kapan berubah.
//
// Ini jalur yang membuat peta "hidup": server menyiarkan `driver.location` setiap kali
// driver melaporkan posisi (aplikasi driver / halaman simulasi), dan layar pelacakan
// mengambil `progress.snapped` dari event itu. Kalau pemetaan ini salah, gejalanya persis
// seperti yang dilaporkan dari perangkat: socket tersambung, status order masuk, tetapi
// ikon motor diam di titik terakhir.
//
// Yang dikunci di sini:
// 1. `driver.location` menggeser `state.vehicle` (posisi yang digambar peta);
// 2. posisi tanpa `progress` (rute belum siap di server) tetap menggeser ikon — jatuh ke
//    posisi mentah driver, bukan tertahan progres lama;
// 3. `order.status` yang mengubah leg memicu pengambilan geometri baru sekali, bukan
//    setiap event;
// 4. sambung ulang mengambil satu snapshot per sambungan (bukan timer, bukan pula
//    geometri yang sudah dimiliki).

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/features/order/data/order_tracking_data.dart';

/// Kanal tiruan tanpa timer: cukup untuk memicu event dan menghitung penyambungan.
class _FakeRealtime implements RealtimeService {
  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  RealtimeConnectionState _state = RealtimeConnectionState.idle;

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => _state;

  @override
  Future<void> subscribeToOrder(String orderId) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {
    await _events.close();
    await _connection.close();
  }

  void emit(OrderChannelEvent event) => _events.add(event);

  void connect() {
    _state = RealtimeConnectionState.connected;
    _connection.add(_state);
  }
}

class _TrackingRepository extends MockBookingRepository {
  _TrackingRepository({required this.snapshot});

  /// Snapshot yang dikembalikan `trackOrder` — uji mengubahnya untuk meniru server
  /// yang sudah berpindah leg.
  ApiOrderTracking snapshot;

  /// Semua panggilan `trackOrder` (dengan atau tanpa geometri).
  int calls = 0;

  /// Panggilan yang meminta geometri (`includeRoute: true`).
  int routeFetches = 0;

  @override
  Future<ApiOrder> getOrder(String orderId) async => _order();

  @override
  Future<ApiOrderTracking> trackOrder(String orderId, {bool includeRoute = true}) async {
    calls++;
    if (includeRoute) routeFetches++;

    return snapshot;
  }
}

ApiOrder _order({OrderStatus status = OrderStatus.driverArriving}) {
  return ApiOrder(
    id: 'o-1',
    code: 'ORD-2026-0001',
    status: status,
    serviceType: 'motor',
    driver: const ApiDriverSummary(id: 'driver-1', name: 'Budi Santoso'),
    pickup: const ApiLocation(address: 'RS Agung', lat: -8.593581, lng: 116.154842),
    drop: const ApiLocation(address: 'Gedung Prima', lat: -8.597485, lng: 116.216812),
    total: 18000,
    canCancel: true,
  );
}

/// Rute ringkas bergeometri — leg pickup berarti origin di posisi driver.
ApiRoute _route(OrderStatus status, RouteLeg leg) {
  return ApiRoute(
    orderId: 'o-1',
    status: status,
    leg: leg,
    origin: const ApiRoutePoint(lat: -8.6, lng: 116.1),
    destination: const ApiRoutePoint(lat: -8.593581, lng: 116.154842),
    points: const [
      ApiRoutePoint(lat: -8.6, lng: 116.1),
      ApiRoutePoint(lat: -8.593581, lng: 116.154842),
    ],
    computedAt: DateTime.utc(2026, 9, 29, 2),
  );
}

ApiOrderTracking _snapshot({
  required OrderStatus status,
  required RouteLeg leg,
  required ApiRoutePoint position,
}) {
  return ApiOrderTracking(
    orderId: 'o-1',
    status: status,
    driver: const ApiDriverSummary(id: 'driver-1', name: 'Budi Santoso'),
    driverLocation: ApiDriverLocation(lat: position.lat, lng: position.lng),
    route: _route(status, leg),
    progress: ApiRouteProgress(
      snapped: position,
      remainingMeters: 900,
      bearingDegrees: 40,
      etaSeconds: 240,
    ),
  );
}

ChannelDriverLocationEvent _location({
  required OrderStatus status,
  required RouteLeg leg,
  required ApiRoutePoint position,
  bool withProgress = true,
}) {
  return ChannelDriverLocationEvent(
    orderId: 'o-1',
    status: status,
    driverLocation: ApiDriverLocation(lat: position.lat, lng: position.lng),
    route: _route(status, leg),
    progress: withProgress
        ? ApiRouteProgress(snapped: position, remainingMeters: 600, bearingDegrees: 55)
        : null,
  );
}

/// Menyelesaikan rangkaian `await` di controller (getOrder → trackOrder → state).
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 1));

/// Membuat controller yang sudah selesai memuat snapshot pertama.
Future<({OrderTrackingController controller, _FakeRealtime realtime, _TrackingRepository repository})>
_started(_TrackingRepository repository) async {
  final realtime = _FakeRealtime();
  final controller = OrderTrackingController(repository, realtime, 'o-1');

  unawaited(controller.start());
  await _settle();
  await _settle();

  return (controller: controller, realtime: realtime, repository: repository);
}

void main() {
  test('event driver.location menggeser posisi ikon motor', () async {
    const start = ApiRoutePoint(lat: -8.6, lng: 116.1);
    const moved = ApiRoutePoint(lat: -8.596, lng: 116.13);

    final started = await _started(
      _TrackingRepository(
        snapshot: _snapshot(
          status: OrderStatus.driverArriving,
          leg: RouteLeg.pickup,
          position: start,
        ),
      ),
    );
    addTearDown(() {
      started.controller.dispose();
      return started.realtime.dispose();
    });

    expect(started.controller.state.vehicle?.lat, closeTo(start.lat, 1e-9));

    started.realtime.emit(
      _location(status: OrderStatus.driverArriving, leg: RouteLeg.pickup, position: moved),
    );
    await _settle();

    // Inilah yang digambar peta: `progress.snapped` dari event, bukan snapshot lama.
    expect(started.controller.state.vehicle?.lat, closeTo(moved.lat, 1e-9));
    expect(started.controller.state.vehicle?.lng, closeTo(moved.lng, 1e-9));
    expect(started.controller.state.bearing, closeTo(55, 0.01));
  });

  test('posisi tetap bergerak saat server belum menghitung progres', () async {
    const start = ApiRoutePoint(lat: -8.6, lng: 116.1);
    const moved = ApiRoutePoint(lat: -8.595, lng: 116.14);

    final started = await _started(
      _TrackingRepository(
        snapshot: _snapshot(
          status: OrderStatus.driverArriving,
          leg: RouteLeg.pickup,
          position: start,
        ),
      ),
    );
    addTearDown(() {
      started.controller.dispose();
      return started.realtime.dispose();
    });

    // Rute belum siap di server (OSRM gagal/timeout) → `progress` null. Ikon **tetap**
    // bergerak: posisi mentah driver lebih baru daripada progres yang tersimpan, jadi
    // progres lama harus dibuang, bukan dipakai menahan ikon di titik lama.
    started.realtime.emit(
      _location(
        status: OrderStatus.driverArriving,
        leg: RouteLeg.pickup,
        position: moved,
        withProgress: false,
      ),
    );
    await _settle();

    expect(started.controller.state.vehicle?.lat, closeTo(moved.lat, 1e-9));
    expect(started.controller.state.vehicle?.lng, closeTo(moved.lng, 1e-9));
  });

  test('leg berganti → geometri rute diambil sekali, bukan tiap event', () async {
    final repository = _TrackingRepository(
      snapshot: _snapshot(
        status: OrderStatus.driverArrived,
        leg: RouteLeg.pickup,
        position: const ApiRoutePoint(lat: -8.5936, lng: 116.1548),
      ),
    );
    final started = await _started(repository);
    addTearDown(() {
      started.controller.dispose();
      return started.realtime.dispose();
    });

    final before = repository.routeFetches;

    // Server sudah memindahkan order ke leg perjalanan sebelum event ini dikirim.
    repository.snapshot = _snapshot(
      status: OrderStatus.tripStarted,
      leg: RouteLeg.trip,
      position: const ApiRoutePoint(lat: -8.594, lng: 116.16),
    );

    started.realtime.emit(
      _location(
        status: OrderStatus.tripStarted,
        leg: RouteLeg.trip,
        position: const ApiRoutePoint(lat: -8.594, lng: 116.16),
      ),
    );
    await _settle();
    await _settle();

    expect(started.controller.state.leg, RouteLeg.trip);
    // Leg berubah `pickup` → `trip`: satu pengambilan geometri baru.
    expect(repository.routeFetches, before + 1);

    // Event berikutnya di leg yang sama tidak memicu permintaan lagi.
    started.realtime.emit(
      _location(
        status: OrderStatus.tripStarted,
        leg: RouteLeg.trip,
        position: const ApiRoutePoint(lat: -8.595, lng: 116.17),
      ),
    );
    await _settle();

    expect(repository.routeFetches, before + 1);
  });

  test('sambung ulang mengambil satu snapshot, bukan berkala', () async {
    final repository = _TrackingRepository(
      snapshot: _snapshot(
        status: OrderStatus.driverArriving,
        leg: RouteLeg.pickup,
        position: const ApiRoutePoint(lat: -8.6, lng: 116.1),
      ),
    );
    final started = await _started(repository);
    addTearDown(() {
      started.controller.dispose();
      return started.realtime.dispose();
    });

    final before = repository.calls;

    // Tiga kali tersambung (mis. putus–sambung karena jaringan seluler): satu snapshot
    // per sambungan — inilah pengganti polling — dan geometri tidak diminta ulang karena
    // sudah dimiliki.
    started.realtime.connect();
    started.realtime.connect();
    started.realtime.connect();
    await _settle();
    await _settle();

    expect(repository.calls, before + 3);
    expect(repository.routeFetches, 1);
    expect(started.controller.state.connection, RealtimeConnectionState.connected);
  });

  test('pengantaran dimulai → pembatalan penumpang ditutup', () async {
    final started = await _started(
      _TrackingRepository(
        snapshot: _snapshot(
          status: OrderStatus.driverArrived,
          leg: RouteLeg.pickup,
          position: const ApiRoutePoint(lat: -8.5936, lng: 116.1548),
        ),
      ),
    );
    addTearDown(() {
      started.controller.dispose();
      return started.realtime.dispose();
    });

    // Snapshot `GET /orders/{id}` memuat `can_cancel: true` dan **tidak** diambil ulang
    // saat status berubah lewat kanal — inilah yang dulu membuat tombol "Batalkan pesanan"
    // tetap tampil selama pengantaran.
    expect(started.controller.state.order?.canCancel, isTrue);
    expect(started.controller.state.canCancel, isTrue);

    // Server sudah memulai pengantaran sebelum event ini terkirim: snapshot berikutnya
    // (dipicu ganti leg) juga sudah berstatus `trip_started`.
    final repository = started.repository;
    repository.snapshot = _snapshot(
      status: OrderStatus.tripStarted,
      leg: RouteLeg.trip,
      position: const ApiRoutePoint(lat: -8.594, lng: 116.16),
    );

    started.realtime.emit(
      const ChannelOrderStatusEvent(orderId: 'o-1', status: OrderStatus.tripStarted),
    );
    await _settle();
    await _settle();

    // Status 5 "Konfirmasi menuju tujuan": penumpang tidak bisa lagi membatalkan sendiri
    // (server membalas 409 lewat `can_cancel`, tombolnya pun hilang).
    expect(started.controller.state.status, OrderStatus.tripStarted);
    expect(started.controller.state.canCancel, isFalse);
    expect(customerCanCancel(OrderStatus.tripStarted), isFalse);
    expect(customerCanCancel(OrderStatus.driverArrived), isTrue);
  });
}
