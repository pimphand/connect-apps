import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/idempotency.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/realtime/ws_realtime_service.dart';
import '../../../core/repositories/booking_repository.dart';

/// Leg rute yang sesuai dengan status order — cerminan `routeLegForStatus()`
/// di backend supaya app dan server sepakat garis mana yang digambar.
RouteLeg routeLegForStatus(OrderStatus status) => switch (status) {
  OrderStatus.pending || OrderStatus.searchingDriver => RouteLeg.trip,
  OrderStatus.driverAssigned ||
  OrderStatus.driverArriving ||
  OrderStatus.driverArrived => RouteLeg.pickup,
  OrderStatus.tripStarted || OrderStatus.completed || OrderStatus.cancelled => RouteLeg.trip,
};

/// Status order yang masih berlangsung — cerminan `ACTIVE_ORDER_STATUSES` di backend
/// (`admin_api/src/server/order.service.ts`). Order aktif tidak bisa ditinggalkan begitu
/// saja: server menolak order baru dengan `ACTIVE_ORDER_EXISTS` sampai order ini selesai
/// atau dibatalkan.
bool isOngoingStatus(OrderStatus status) =>
    status != OrderStatus.completed && status != OrderStatus.cancelled;

/// Status yang boleh dibatalkan penumpang **sendiri** — cerminan `CANCELLABLE_STATUSES`
/// di backend (`admin_api/src/types/orders.ts`).
///
/// Kenapa perlu ada di klien walau server sudah mengirim `can_cancel`: flag itu ikut
/// snapshot order (`GET /orders/{id}`), dan snapshot **tidak diambil ulang** saat status
/// berubah lewat kanal — layar pelacakan hanya menyalin status baru ke objek order yang
/// sudah dipegang. Jadi `can_cancel: true` dari saat order masih dijemput tetap `true`
/// ketika pengantaran sudah berjalan, dan tombol "Batalkan pesanan" ikut masih tampil.
/// Aturannya di sini menutup celah itu; pembatalannya sendiri tetap divalidasi server
/// (`409 ORDER_INVALID_STATUS`).
bool customerCanCancel(OrderStatus status) => switch (status) {
  OrderStatus.pending ||
  OrderStatus.searchingDriver ||
  OrderStatus.driverAssigned ||
  OrderStatus.driverArriving ||
  OrderStatus.driverArrived => true,
  OrderStatus.tripStarted || OrderStatus.completed || OrderStatus.cancelled => false,
};

class OrderTrackingState {
  const OrderTrackingState({
    this.order,
    this.tracking,
    this.polyline = const [],
    this.leg,
    this.connection = RealtimeConnectionState.idle,
    this.loading = true,
    this.cancelling = false,
    this.errorMessage,
    this.lastUpdated,
  });

  /// Detail order (alamat, tarif, status boleh dibatalkan).
  final ApiOrder? order;

  /// Snapshot pelacakan terakhir (driver, posisi, progres).
  final ApiOrderTracking? tracking;

  /// Geometri rute yang sedang digambar; dipertahankan saat snapshot berikutnya
  /// memakai `include_route=false` supaya garis tidak hilang.
  final List<ApiRoutePoint> polyline;
  final RouteLeg? leg;

  final RealtimeConnectionState connection;
  final bool loading;
  final bool cancelling;
  final String? errorMessage;
  final DateTime? lastUpdated;

  OrderStatus get status => tracking?.status ?? order?.status ?? OrderStatus.searchingDriver;

  ApiRouteProgress? get progress => tracking?.progress;

  /// Posisi ikon motor: pakai `progress.snapped` (sudah menempel di jalan);
  /// kalau belum ada, jatuh ke posisi mentah driver supaya peta tidak kosong.
  ApiRoutePoint? get vehicle {
    final snapped = tracking?.progress?.snapped;
    if (snapped != null) return snapped;

    final location = tracking?.driverLocation;
    if (location == null) return null;

    return ApiRoutePoint(lat: location.lat, lng: location.lng);
  }

  double get bearing => tracking?.progress?.bearingDegrees ?? 0;

  int get etaSeconds => tracking?.progress?.etaSeconds ?? 0;

  int get remainingMeters => tracking?.progress?.remainingMeters ?? 0;

  ApiDriverSummary? get driver => tracking?.driver ?? order?.driver;

  bool get isFinished => !isOngoingStatus(status);

  /// Boleh dibatalkan penumpang **sekarang**: kata server (`can_cancel`) digabung status
  /// terbaru, karena flag itu tidak ikut berubah saat status datang dari kanal.
  bool get canCancel => (order?.canCancel ?? false) && customerCanCancel(status);

  bool get isOngoing => !isFinished;

  /// Realtime aktif: socket tersambung, atau app sadar sedang menyambung ulang.
  bool get realtimeActive =>
      connection == RealtimeConnectionState.connected ||
      connection == RealtimeConnectionState.reconnecting ||
      connection == RealtimeConnectionState.connecting;

  OrderTrackingState copyWith({
    ApiOrder? order,
    ApiOrderTracking? tracking,
    List<ApiRoutePoint>? polyline,
    RouteLeg? leg,
    RealtimeConnectionState? connection,
    bool? loading,
    bool? cancelling,
    String? errorMessage,
    bool clearError = false,
    DateTime? lastUpdated,
  }) {
    return OrderTrackingState(
      order: order ?? this.order,
      tracking: tracking ?? this.tracking,
      polyline: polyline ?? this.polyline,
      leg: leg ?? this.leg,
      connection: connection ?? this.connection,
      loading: loading ?? this.loading,
      cancelling: cancelling ?? this.cancelling,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}

/// Menggabungkan dua sumber data untuk satu order:
///
/// 1. **Snapshot** `GET /orders/{id}/track` — satu-satunya sumber geometri rute, diambil
///    sekali **setiap kali kanal tersambung** (termasuk setelah putus).
/// 2. **Kanal WebSocket** — satu-satunya sumber pembaruan setelah itu (`order.status`,
///    `driver.location`).
///
/// Tidak ada polling di mana pun: kalau socket putus, layar menandai dirinya sedang menyambung
/// ulang dan menunggu sambungan berikutnya — bukan meminta data berulang kali (aturan di
/// `docs/realtime_channel.md`).
///
/// Socket-nya **bukan milik controller ini**, melainkan `orderRealtimeProvider(orderId)` —
/// layar chat menyimak percakapan lewat socket yang sama, jadi membuka chat tidak menambah
/// koneksi kedua ke Durable Object yang sama.
class OrderTrackingController extends StateNotifier<OrderTrackingState> {
  OrderTrackingController(this._repository, this._realtime, this.orderId)
    : super(const OrderTrackingState());

  final BookingRepository _repository;
  final RealtimeService _realtime;
  final String orderId;

  StreamSubscription<OrderChannelEvent>? _events;
  StreamSubscription<RealtimeConnectionState>? _connection;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Penyambungan kanal dikerjakan `orderRealtimeProvider` saat pertama kali diambil;
    // di sini cukup menyimak stream-nya.
    _events = _realtime.events.listen(_onEvent);
    _connection = _realtime.connectionState.listen(_onConnectionChange);

    await _loadOrder();
    await refresh(includeRoute: true);
  }

  Future<void> _loadOrder() async {
    try {
      final order = await _repository.getOrder(orderId);
      if (!mounted) return;
      state = state.copyWith(order: order);
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(errorMessage: error.message);
    }
  }

  /// Mengambil snapshot terbaru. `includeRoute` hanya perlu `true` saat geometri
  /// belum dimiliki atau saat leg berganti.
  Future<void> refresh({bool includeRoute = false}) async {
    try {
      final tracking = await _repository.trackOrder(orderId, includeRoute: includeRoute);
      if (!mounted) return;

      final route = tracking.route;
      final fetched = route?.polyline ?? const <ApiRoutePoint>[];

      state = state.copyWith(
        tracking: tracking,
        // Geometri lama dipertahankan kalau respons ini tidak membawa titik.
        polyline: fetched.isNotEmpty ? fetched : state.polyline,
        leg: route?.leg ?? state.leg,
        loading: false,
        clearError: true,
        lastUpdated: DateTime.now(),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  void _onConnectionChange(RealtimeConnectionState connection) {
    if (!mounted) return;
    state = state.copyWith(connection: connection);

    // Kanal tidak menyimpan riwayat: setiap kali tersambung (termasuk setelah putus),
    // samakan keadaan dengan satu snapshot. Inilah pengganti polling — sekali per sambungan,
    // bukan berkala.
    if (connection == RealtimeConnectionState.connected) {
      unawaited(refresh(includeRoute: state.polyline.isEmpty));
    }
  }

  void _onEvent(OrderChannelEvent event) {
    if (!mounted) return;

    switch (event) {
      case ChannelOrderStatusEvent(:final status):
        _applyStatus(status);

      case ChannelDriverLocationEvent(
        :final status,
        :final driverLocation,
        :final route,
        :final progress,
      ):
        final current = state.tracking;
        final legChanged = route != null && route.leg != state.leg;

        state = state.copyWith(
          tracking: current?.copyWith(
            status: status,
            driverLocation: driverLocation ?? current.driverLocation,
            route: route ?? current.route,
            // Progres **tidak boleh lebih tua daripada posisinya**. `vehicle` digambar dari
            // `progress.snapped`, jadi mempertahankan progres lama saat event sudah membawa
            // posisi mentah yang lebih baru akan membekukan ikon motor di titik terakhir —
            // persis gejala "peta penumpang tidak bergerak". Progres yang hilang hanya
            // menghilangkan angka sisa jarak/ETA sesaat (layar sudah menanganinya), jauh lebih
            // baik daripada posisi driver yang tidak pernah bergerak.
            progress: progress ?? (driverLocation == null ? current.progress : null),
          ),
          polyline: route != null && route.polyline.isNotEmpty
              ? route.polyline
              : state.polyline,
          leg: route?.leg ?? state.leg,
          lastUpdated: DateTime.now(),
        );

        // Leg berganti (mis. penjemputan selesai) → geometri baru harus diambil.
        if (legChanged) unawaited(refresh(includeRoute: true));

      case ChannelErrorEvent(:final code):
        state = state.copyWith(errorMessage: 'Kanal realtime: $code');

      // Chat memakai socket yang sama tetapi punya penyimaknya sendiri
      // (`ChatController`) — layar pelacakan tidak perlu memprosesnya.
      case ChannelChatMessageEvent():
      case ChannelChatReadEvent():
      case ChannelReadyEvent():
      case ChannelPongEvent():
        break;
    }
  }

  void _applyStatus(OrderStatus status) {
    final current = state.tracking;
    final legChanged = routeLegForStatus(status) != state.leg;

    state = state.copyWith(
      tracking: current?.copyWith(status: status),
      order: state.order?.copyWith(status: status),
      leg: legChanged ? routeLegForStatus(status) : state.leg,
      lastUpdated: DateTime.now(),
    );

    if (legChanged) unawaited(refresh(includeRoute: true));
  }

  Future<bool> cancelOrder(String reason) async {
    if (state.cancelling) return false;
    state = state.copyWith(cancelling: true, clearError: true);

    try {
      final order = await _repository.cancelOrder(
        orderId: orderId,
        reason: reason,
        idempotencyKey: newIdempotencyKey('cancel'),
      );

      if (!mounted) return false;
      state = state.copyWith(
        order: order,
        tracking: state.tracking?.copyWith(status: order.status),
        cancelling: false,
      );
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;
      state = state.copyWith(cancelling: false, errorMessage: error.message);
      return false;
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _connection?.cancel();
    // Socket **tidak** ditutup di sini: ia milik `orderRealtimeProvider` yang dipakai
    // bersama dengan layar chat. Menutupnya dari sini akan memutus percakapan yang
    // sedang dibuka pengguna.
    super.dispose();
  }
}

/// **Satu socket per order**, dipakai bersama layar pelacakan dan layar chat.
///
/// Sebelumnya setiap layar membuat layanan realtime-nya sendiri. Itu tidak lagi cukup
/// setelah chat memakai kanal yang sama: membuka layar chat dari layar pelacakan akan
/// menambah koneksi kedua ke Durable Object yang sama — dua socket untuk satu percakapan,
/// `ready` dua kali, dan posisi driver yang disiarkan dua kali. Karena itu kepemilikan
/// socket pindah ke provider ini: dibuat sekali per order, disambungkan sekali, dan ditutup
/// saat konsumen terakhirnya (pelacakan atau chat) dibuang.
final orderRealtimeProvider = Provider.autoDispose.family<RealtimeService, String>((ref, orderId) {
  final service = ref.watch(realtimeServiceFactoryProvider)();

  unawaited(service.subscribeToOrder(orderId));
  ref.onDispose(() => unawaited(service.dispose()));

  return service;
});

final orderTrackingProvider = StateNotifierProvider.autoDispose
    .family<OrderTrackingController, OrderTrackingState, String>((ref, orderId) {
      final controller = OrderTrackingController(
        ref.watch(bookingRepositoryProvider),
        ref.watch(orderRealtimeProvider(orderId)),
        orderId,
      );

      unawaited(controller.start());
      return controller;
    });

/// Detail order untuk layar riwayat/detail (`GET /order/{id}`).
final orderDetailProvider = FutureProvider.autoDispose.family<ApiOrder, String>((ref, orderId) {
  return ref.watch(bookingRepositoryProvider).getOrder(orderId);
});

/// Order yang masih berlangsung pada satu halaman riwayat; `null` kalau tidak ada.
///
/// Server hanya mengizinkan **satu** order aktif per penumpang, dan order itu selalu yang
/// terbaru — order baru ditolak dengan `ACTIVE_ORDER_EXISTS` selama yang lama belum
/// selesai. Jadi halaman pertama riwayat sudah memuatnya; pemindaian tetap dilakukan
/// supaya pemakai tidak bergantung pada urutan halaman yang bisa berubah.
ApiOrder? firstOngoingOrder(Iterable<ApiOrder> orders) {
  for (final order in orders) {
    if (isOngoingStatus(order.status)) return order;
  }
  return null;
}

/// Order penumpang yang masih berlangsung, kalau ada.
final activeOrderProvider = FutureProvider.autoDispose<ApiOrder?>((ref) async {
  final page = await ref.watch(bookingRepositoryProvider).getOrderHistory(limit: 20);
  return firstOngoingOrder(page.items);
});
