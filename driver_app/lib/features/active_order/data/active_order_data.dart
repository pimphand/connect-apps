import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/location/location_service.dart';
import '../../../core/maps/http_map_service.dart';
import '../../../core/maps/map_service.dart';
import '../../../core/maps/map_types.dart';
import '../../../core/maps/off_route.dart';
import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/realtime/ws_realtime_service.dart';
import '../../../core/repositories/driver_repository.dart';
import '../../auth/data/auth_controller.dart';

/// Leg rute yang sesuai dengan status order — cerminan `routeLegForStatus()` di server
/// (`admin_api/src/server/route.service.ts`) supaya app dan server sepakat garis mana yang
/// digambar, bahkan saat klien tidak mengirim `leg` sama sekali.
RouteLeg routeLegForStatus(OrderStatus status) => switch (status) {
  OrderStatus.pending || OrderStatus.searchingDriver => RouteLeg.trip,
  OrderStatus.driverAssigned ||
  OrderStatus.driverArriving ||
  OrderStatus.driverArrived => RouteLeg.pickup,
  OrderStatus.tripStarted || OrderStatus.completed || OrderStatus.cancelled => RouteLeg.trip,
};

/// Aksi transisi yang bisa dilakukan driver pada order aktifnya (§5.2).
///
/// Urutannya sengaja mengikuti perjalanan, bukan abjad: dari daftar ini tombol "aksi
/// berikutnya" dihitung, sehingga satu tempat saja yang mendefinisikan mesin fasenya.
enum OrderAction { arriving, pickupComplete, start, complete }

extension OrderActionX on OrderAction {
  String get label => switch (this) {
    OrderAction.arriving => 'Saya dalam perjalanan',
    OrderAction.pickupComplete => 'Sudah sampai',
    OrderAction.start => 'Mulai perjalanan',
    OrderAction.complete => 'Selesaikan',
  };

  /// Keterangan singkat di bawah tombol — menjelaskan apa yang terjadi pada status order.
  String get hint => switch (this) {
    OrderAction.arriving => 'Penumpang melihatmu sedang menuju titik jemput.',
    OrderAction.pickupComplete => 'Penumpang menaiki kendaraan; pengantaran langsung dimulai.',
    OrderAction.start => 'Perjalanan menuju tujuan dimulai.',
    OrderAction.complete => 'Perjalanan ditutup dan pembayaran diproses.',
  };
}

/// Order mana yang sedang dijalankan driver ini; `null` = tidak ada.
///
/// Dipisah dari [activeOrderProvider] karena dua pertanyaan berbeda: "apakah saya sedang
/// bekerja?" (satu nilai untuk seluruh aplikasi — dipakai beranda, pelapor lokasi, dan
/// penjaga tombol Online) versus "bagaimana keadaan order itu?" (per order).
class ActiveOrderIdController extends StateNotifier<String?> {
  ActiveOrderIdController(this._repository) : super(null) {
    unawaited(restore());
  }

  final DriverRepository _repository;

  /// Memulihkan order aktif saat aplikasi dibuka (atau dibuka ulang setelah ditutup):
  /// customer bisa saja membatalkan order selama aplikasi tidur (§11), jadi keadaan ini
  /// selalu dibaca dari server, bukan dari ingatan lokal.
  Future<void> restore() async {
    try {
      final page = await _repository.listOrders(limit: 20);

      for (final order in page.items) {
        if (isActiveOrderStatus(order.status)) {
          if (mounted) state = order.id;
          return;
        }
      }

      if (mounted) state = null;
    } on ApiException {
      // Diabaikan: beranda tetap bisa dipakai, dan tawaran order tetap berjalan. Kalau order
      // memang ada, layar order aktif akan memulihkannya sendiri saat dibuka.
    }
  }

  void set(String orderId) {
    if (mounted) state = orderId;
  }

  void clear() {
    if (mounted) state = null;
  }
}

final activeOrderIdProvider = StateNotifierProvider<ActiveOrderIdController, String?>(
  (ref) => ActiveOrderIdController(ref.watch(driverRepositoryProvider)),
);

class ActiveOrderState {
  const ActiveOrderState({
    this.order,
    this.polyline = const [],
    this.leg,
    this.progress,
    this.connection = RealtimeConnectionState.idle,
    this.loading = true,
    this.acting,
    this.errorMessage,
    this.notice,
    this.lastUpdated,
    this.offRoute = false,
    this.rawVehicle,
    this.rawBearing = 0,
  });

  final ApiOrder? order;

  /// Geometri rute dari server; dipertahankan saat snapshot berikutnya memakai
  /// `include_route=false` supaya garis tidak hilang. Saat driver keluar jalur, isinya
  /// adalah garis hasil generate ulang lokal (lihat `_regenerateRoute`).
  final List<ApiRoutePoint> polyline;
  final RouteLeg? leg;
  final ApiRouteProgress? progress;
  final RealtimeConnectionState connection;
  final bool loading;

  /// `true` saat posisi GPS mentah berada jauh dari jalur tetap. Selama itu ikon motor
  /// mengikuti [rawVehicle], bukan `progress.snapped` yang membeku di garis lama.
  final bool offRoute;

  /// Pembacaan GPS mentah terakhir; dipakai mendeteksi keluar jalur dan menggerakkan ikon.
  final ApiRoutePoint? rawVehicle;

  /// Arah gerak dari dua posisi mentah terakhir (derajat, 0 = utara).
  final double rawBearing;

  /// Aksi yang sedang dikirim ke server (`null` = tidak ada tombol yang berjalan).
  final OrderAction? acting;
  final String? errorMessage;

  /// Pesan sekali-tampil untuk keadaan yang bukan kesalahan pengguna (mis. order dibatalkan).
  final String? notice;
  final DateTime? lastUpdated;

  OrderStatus get status => order?.status ?? OrderStatus.pending;

  bool get isFinished =>
      status == OrderStatus.completed || status == OrderStatus.cancelled;

  bool get isBusy => acting != null;

  /// Posisi ikon motor.
  ///
  /// Di jalur tetap: `progress.snapped` dari server (sudah ditempelkan ke garis), supaya
  /// ikon tidak berjalan di luar jalan (§5.5). Saat keluar jalur: posisi GPS **mentah**,
  /// karena `snapped` membeku di titik terdekat garis lama sehingga ikon tampak diam di
  /// tempat sementara driver sudah jauh — justru itu yang dilaporkan pengguna.
  ApiRoutePoint? get vehicle =>
      offRoute && rawVehicle != null ? rawVehicle : progress?.snapped;

  double get bearing {
    if (offRoute && rawVehicle != null) return rawBearing;
    return progress?.bearingDegrees ?? 0;
  }
  int get etaSeconds => progress?.etaSeconds ?? 0;
  int get remainingMeters => progress?.remainingMeters ?? 0;

  /// Tombol aksi berikutnya menurut **status dari server**.
  ///
  /// `driver_arrived` memakai `start` (dua-tombol), sementara jalur satu-tombol
  /// (`pickup-complete`) dilewati dari `driver_arriving` — keduanya sah menurut server.
  OrderAction? get nextAction {
    if (isFinished) return null;

    return switch (status) {
      OrderStatus.driverAssigned => OrderAction.arriving,
      OrderStatus.driverArriving => OrderAction.pickupComplete,
      OrderStatus.driverArrived => OrderAction.start,
      OrderStatus.tripStarted => OrderAction.complete,
      // `isFinished` sudah menangkap keduanya di atas; cabang ini ada supaya switch-nya tetap
      // lengkap kalau nanti ada status baru yang ditambahkan server.
      OrderStatus.pending ||
      OrderStatus.searchingDriver ||
      OrderStatus.completed ||
      OrderStatus.cancelled => null,
    };
  }

  bool get realtimeActive =>
      connection == RealtimeConnectionState.connected ||
      connection == RealtimeConnectionState.reconnecting ||
      connection == RealtimeConnectionState.connecting;

  ActiveOrderState copyWith({
    ApiOrder? order,
    List<ApiRoutePoint>? polyline,
    RouteLeg? leg,
    ApiRouteProgress? progress,
    bool clearProgress = false,
    RealtimeConnectionState? connection,
    bool? loading,
    OrderAction? acting,
    bool clearActing = false,
    String? errorMessage,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
    DateTime? lastUpdated,
    bool? offRoute,
    ApiRoutePoint? rawVehicle,
    double? rawBearing,
  }) {
    return ActiveOrderState(
      order: order ?? this.order,
      polyline: polyline ?? this.polyline,
      leg: leg ?? this.leg,
      progress: clearProgress ? null : (progress ?? this.progress),
      connection: connection ?? this.connection,
      loading: loading ?? this.loading,
      acting: clearActing ? null : (acting ?? this.acting),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      notice: clearNotice ? null : (notice ?? this.notice),
      lastUpdated: lastUpdated ?? this.lastUpdated,
      offRoute: offRoute ?? this.offRoute,
      rawVehicle: rawVehicle ?? this.rawVehicle,
      rawBearing: rawBearing ?? this.rawBearing,
    );
  }
}

/// Menggabungkan dua sumber untuk satu order yang sedang dijalankan:
///
/// 1. **Snapshot** `GET /driver/orders/{id}` + `GET /orders/{id}/route` — detail order dan
///    geometri rute. Diambil sekali saat layar dibuka dan sekali lagi setiap kali kanal
///    tersambung (kanal tidak menyimpan riwayat — `docs/realtime_channel.md` §3).
/// 2. **Kanal WebSocket** order — sumber pembaruan setelahnya (`order.status`,
///    `driver.location` dari laporannya sendiri).
///
/// Tidak ada polling: saat socket putus, layar menandai dirinya sedang menyambung ulang dan
/// menunggu sambungan berikutnya, bukan meminta data berulang kali.
class ActiveOrderController extends StateNotifier<ActiveOrderState> {
  ActiveOrderController(this._ref, this._repository, this._realtime, this.orderId)
    : super(const ActiveOrderState());

  final Ref _ref;
  final DriverRepository _repository;
  final RealtimeService _realtime;
  final String orderId;

  StreamSubscription<OrderChannelEvent>? _events;
  StreamSubscription<RealtimeConnectionState>? _connection;
  StreamSubscription<Position>? _positions;

  /// Deteksi keluar jalur + nilai jalur tetap sebagai pembanding.
  ///
  /// `_referencePolyline` sengaja **terpisah** dari `state.polyline`: garis yang tampil
  /// bisa diganti hasil generate ulang lokal, sementara lama keluar jalur harus diukur
  /// terhadap jalur yang sudah ditetapkan, bukan terhadap garis penggantinya.
  final OffRouteTracker _offRoute = OffRouteTracker();
  List<ApiRoutePoint> _referencePolyline = const [];
  ApiRoutePoint? _lastRawFix;
  bool _started = false;

  /// Posisi perangkat sudah diminta ulang untuk perjalanan ini (satu kali per order).
  ///
  /// Pembacaan ulang boleh dimulai lebih awal (saat tombol Selesaikan ditekan) supaya
  /// posisinya siap tepat saat status berubah. Tiap pembacaan juga memanggil reverse
  /// geocode, jadi pembacaan kedua di [_endTrip] hanya akan membuang hasil yang pertama.
  bool _deviceLocationRefreshed = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;

    _events = _realtime.events.listen(_onEvent);
    _connection = _realtime.connectionState.listen(_onConnectionChange);

    // Posisi mentah, di luar `progress.snapped`: dipakai mendeteksi keluar jalur dan
    // menggerakkan ikon begitu jalur tetap tidak lagi mewakili posisi driver.
    _positions = _ref.read(locationServiceProvider).positionStream().listen(
      _onPosition,
      onError: (Object _) {
        // Izin dicabut / GPS mati: hentikan pantauan; layar tetap hidup dengan data terakhir.
        _positions?.cancel();
        _positions = null;
      },
    );

    await _loadOrder();
    await refresh(includeRoute: true);
  }

  Future<void> _loadOrder() async {
    try {
      final order = await _repository.getOrder(orderId);
      if (!mounted) return;

      state = state.copyWith(order: order, loading: false, clearError: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  /// Mengambil rute terbaru. `includeRoute: true` hanya saat geometri belum dimiliki atau
  /// saat leg berganti; panggilan lain cukup `false` dan mempertahankan polyline yang ada.
  Future<void> refresh({bool includeRoute = false}) async {
    try {
      final result = await _repository.getOrderRoute(orderId, includeRoute: includeRoute);
      if (!mounted) return;

      final fetched = result.route.polyline;

      if (fetched.isNotEmpty) {
        // Geometri server adalah "jalur yang ditetapkan" — pembanding deteksi keluar jalur.
        if (!_samePolyline(fetched, _referencePolyline)) _offRoute.resetStint();
        _referencePolyline = fetched;
      }

      // Selama keluar jalur, garis yang tampil adalah hasil generate ulang lokal; snapshot
      // server tidak menimpanya sampai driver kembali ke jalur tetap.
      final display = fetched.isEmpty
          ? state.polyline
          : (state.offRoute ? state.polyline : fetched);

      state = state.copyWith(
        polyline: display,
        leg: result.route.leg,
        progress: result.progress,
        loading: false,
        clearError: true,
        lastUpdated: DateTime.now(),
      );
    } on ApiException catch (error) {
      if (!mounted) return;

      // `ROUTE_UNAVAILABLE` normal sebelum driver melapor posisi pertama; jangan tampilkan
      // sebagai kesalahan yang menakutkan, cukup biarkan garisnya kosong sementara.
      state = state.copyWith(
        loading: false,
        errorMessage: error.code == 'ROUTE_UNAVAILABLE' ? null : error.message,
      );
    }
  }

  void _onConnectionChange(RealtimeConnectionState connection) {
    if (!mounted) return;
    state = state.copyWith(connection: connection);

    if (connection == RealtimeConnectionState.connected) {
      // Satu snapshot per sambungan — pengganti polling.
      unawaited(refresh(includeRoute: state.polyline.isEmpty));
    }
  }

  /// Satu pembacaan GPS mentah: perbarui posisi ikon dan, bila driver keluar dari jalur
  /// tetap, minta garis rute digambar ulang.
  void _onPosition(Position position) {
    if (!mounted) return;

    final at = DateTime.now();
    final fix = ApiRoutePoint(lat: position.latitude, lng: position.longitude);
    final result = _offRoute.update(
      position: fix,
      route: _referencePolyline,
      at: at,
    );

    final bearing = _rawBearingFor(fix);

    if (!result.offRoute) {
      // Selama di jalur, ikon sudah memakai `progress.snapped`; menyimpan posisi mentah
      // setiap detik hanya akan membangun ulang layar tanpa mengubah apa pun.
      if (state.offRoute) {
        state = state.copyWith(
          offRoute: false,
          rawVehicle: fix,
          rawBearing: bearing,
          lastUpdated: at,
        );
        // Kembali ke jalur tetap: ambil ulang geometri kanonik dari server supaya garis dan
        // ETA kembali memakai satu sumber yang sama dengan peta penumpang.
        unawaited(refresh(includeRoute: true));
      }
      return;
    }

    state = state.copyWith(
      offRoute: true,
      rawVehicle: fix,
      rawBearing: bearing,
      lastUpdated: at,
    );

    final anchor = result.anchor;
    final shouldRegenerate =
        result.decision == OffRouteDecision.regenerateFromPosition ||
        result.decision == OffRouteDecision.regenerateFromAnchor;
    if (shouldRegenerate && anchor != null) {
      unawaited(
        _regenerateRoute(anchor, state.leg ?? routeLegForStatus(state.status)),
      );
    }
  }

  /// Arah gerak dari dua posisi mentah terakhir.
  ///
  /// Pembacaan yang terlalu dekat (< 5 m) tidak memberi arah yang berarti — pertahankan
  /// arah sebelumnya supaya ikon tidak berputar liar saat driver berhenti.
  double _rawBearingFor(ApiRoutePoint fix) {
    final previous = _lastRawFix;
    _lastRawFix = fix;

    if (previous == null) return state.rawBearing;

    final distance = haversineMeters(
      previous.lat,
      previous.lng,
      fix.lat,
      fix.lng,
    );
    if (distance < 5) return state.rawBearing;

    return bearingBetween(previous, fix);
  }

  /// Menggambar ulang rute dari [from] ke titik tujuan leg lewat penyedia peta klien.
  ///
  /// Sengaja hanya di sisi driver: geometri server untuk leg `pickup` dibekukan saat ACC
  /// supaya peta penumpang tidak melompat-lompat, jadi garis pengganti jalur tidak boleh
  /// menimpa penyimpanan itu. Yang berubah di sini hanya tampilan driver.
  Future<void> _regenerateRoute(ApiRoutePoint from, RouteLeg leg) async {
    final target = _targetForLeg(leg);
    if (target == null) return;

    try {
      final result = await _ref.read(mapServiceProvider).getRoute(
        origin: LocationResult(
          latitude: from.lat,
          longitude: from.lng,
          address: '',
        ),
        destination: LocationResult(
          latitude: target.lat,
          longitude: target.lng,
          address: target.address,
        ),
      );
      if (!mounted) return;

      final points = result.points
          .map((point) => ApiRoutePoint(lat: point.latitude, lng: point.longitude))
          .toList(growable: false);
      if (points.length < 2) return;

      state = state.copyWith(polyline: points, lastUpdated: DateTime.now());
    } on MapServiceException {
      // Penyedia rute gagal secara tak terduga: gambar garis lurus ke tujuan — sama seperti
      // fallback backend — supaya driver tetap punya arah alih-alih garis lama yang sudah
      // ditinggalkan. Ikon tetap mengikuti posisi mentah.
      if (!mounted) return;
      state = state.copyWith(
        polyline: [from, ApiRoutePoint(lat: target.lat, lng: target.lng)],
        lastUpdated: DateTime.now(),
      );
    }
  }

  /// Titik akhir leg yang sedang dijalani: titik jemput saat penjemputan, tujuan saat antar.
  ApiLocation? _targetForLeg(RouteLeg leg) {
    final order = state.order;
    if (order == null) return null;

    return leg == RouteLeg.pickup ? order.pickup : order.drop;
  }

  static bool _samePolyline(List<ApiRoutePoint> a, List<ApiRoutePoint> b) {
    if (identical(a, b)) return true;
    if (a.isEmpty || b.isEmpty || a.length != b.length) return false;

    final first = a.first;
    final last = a.last;
    return first.lat == b.first.lat &&
        first.lng == b.first.lng &&
        last.lat == b.last.lat &&
        last.lng == b.last.lng;
  }

  void _onEvent(OrderChannelEvent event) {
    if (!mounted) return;

    switch (event) {
      case ChannelOrderStatusEvent(:final status):
        _applyStatus(status);

      case ChannelDriverLocationEvent(:final status, :final route, :final progress):
        final legChanged = route != null && route.leg != state.leg;

        state = state.copyWith(
          order: state.order?.copyWith(status: status),
          // Event kanal biasanya hanya membawa ringkasan rute tanpa geometri; kalau ada
          // geometri baru pun, garis hasil generate ulang lokal tidak ditimpa selagi
          // driver masih di luar jalur.
          polyline: !state.offRoute && route != null && route.polyline.isNotEmpty
              ? route.polyline
              : state.polyline,
          leg: route?.leg ?? state.leg,
          // Progres yang hilang hanya menghilangkan angka sisa jarak sesaat.
          progress: progress ?? state.progress,
          lastUpdated: DateTime.now(),
        );

        if (legChanged) unawaited(refresh(includeRoute: true));

      case ChannelErrorEvent(:final code):
        state = state.copyWith(errorMessage: 'Kanal realtime: $code');

      case ChannelChatMessageEvent():
      case ChannelChatReadEvent():
      case ChannelReadyEvent():
      case ChannelPongEvent():
        break;
    }
  }

  void _applyStatus(OrderStatus status) {
    final legChanged = routeLegForStatus(status) != state.leg;

    state = state.copyWith(
      order: state.order?.copyWith(status: status),
      leg: legChanged ? routeLegForStatus(status) : state.leg,
      lastUpdated: DateTime.now(),
    );

    if (legChanged) unawaited(refresh(includeRoute: true));
    if (status == OrderStatus.completed || status == OrderStatus.cancelled) {
      _endTrip(status);
    }
  }

  /// Perjalanan dianggap berakhir: order aktif dilepas, posisi perangkat dibaca ulang, dan
  /// profil disegarkan.
  ///
  /// Pembacaan ulang posisi inilah yang membuat titik di peta **langsung kembali ke lokasi
  /// asli perangkat** setelah order selesai. Tanpanya, peta memakai lokasi terakhir yang
  /// pernah diminta (bisa berjam-jam lama, dari saat aplikasi dibuka), sehingga titiknya
  /// terasa "nyangkut" di perjalanan yang baru saja diselesaikan.
  ///
  /// Nilai lama sengaja tidak dikosongkan lebih dulu: provider yang sedang dibaca ulang
  /// tetap membawa nilai sebelumnya (`isLoading` + nilai lama), jadi peta tidak berkedip ke
  /// tampilan netral selama GPS membaca posisi terbaru.
  void _endTrip(OrderStatus status) {
    _ref.read(activeOrderIdProvider.notifier).clear();
    _refreshDeviceLocation();
    _refreshProfileAfterTrip(status);
  }

  /// Membaca ulang posisi perangkat supaya titik di peta kembali ke lokasi aslinya.
  void _refreshDeviceLocation() {
    if (_deviceLocationRefreshed) return;
    _deviceLocationRefreshed = true;

    _ref.invalidate(currentLocationProvider);
  }

  /// Membaca ulang profil begitu perjalanan berakhir.
  ///
  /// Penyelesaian perjalanan bisa mengubah keadaan driver di server: biaya layanan order tunai
  /// dipotong dari saldonya, dan kalau sisanya di bawah batas, server memaksanya Offline. Kanal
  /// tawaran sudah tertutup selama ada order — jadi event-nya tidak akan sampai ke sini, dan
  /// profilnya harus dibaca sekali di momen ini, bukan dengan timer.
  void _refreshProfileAfterTrip(OrderStatus status) {
    if (status != OrderStatus.completed) return;
    unawaited(_ref.read(authControllerProvider.notifier).refreshProfile());
  }

  /// Menjalankan satu aksi transisi.
  ///
  /// Server adalah sumber kebenaran: state diambil dari respons, dan `409 ORDER_INVALID_STATUS`
  /// tidak ditebak-tebak — ordernya dibaca ulang supaya UI mengikuti keadaan sebenarnya (§10.4).
  Future<bool> act(OrderAction action) async {
    if (state.acting != null) return false;
    state = state.copyWith(acting: action, clearError: true, clearNotice: true);

    // Begitu tombol Selesaikan ditekan, posisi perangkat mulai dibaca ulang. GPS hampir
    // selalu lebih cepat daripada respons server, jadi saat status berubah menjadi
    // `completed` titik "Anda di sini" sudah menunjuk lokasi asli — peta tidak sempat
    // menampilkan titik lama dari order yang diselesaikan.
    if (action == OrderAction.complete) _refreshDeviceLocation();

    try {
      final order = await switch (action) {
        OrderAction.arriving => _repository.markArriving(orderId),
        OrderAction.pickupComplete => _repository.pickupComplete(orderId),
        OrderAction.start => _repository.startTrip(orderId),
        OrderAction.complete => _repository.completeTrip(orderId),
      };

      if (!mounted) return false;

      state = state.copyWith(
        order: order,
        clearActing: true,
        notice: switch (order.status) {
          OrderStatus.tripStarted => 'Perjalanan dimulai. Antar penumpang ke tujuan.',
          OrderStatus.completed => 'Perjalanan selesai.',
          OrderStatus.cancelled => 'Order dibatalkan penumpang.',
          _ => null,
        },
      );

      // Rute bisa berganti leg setelah transisi (penjemputan → pengantaran), dan progresnya
      // ikut berubah — jadi geometrinya perlu diambil ulang, bukan hanya statusnya.
      await refresh(includeRoute: true);

      if (order.status == OrderStatus.completed || order.status == OrderStatus.cancelled) {
        _endTrip(order.status);
      }

      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;

      state = state.copyWith(clearActing: true);

      switch (error.code) {
        case 'ORDER_INVALID_STATUS':
          // Status di layar sudah tidak cocok dengan server. Bacalah ulang, jangan menebak.
          state = state.copyWith(notice: error.message);
          await _loadOrder();
          await refresh(includeRoute: true);
        case 'NOT_FOUND':
          state = state.copyWith(notice: 'Order ini tidak lagi tersedia untukmu.');
          _endTrip(state.status);
        default:
          state = state.copyWith(errorMessage: error.message);
      }

      return false;
    }
  }

  /// Menutup pesan sekali-tampil setelah ditampilkan layar.
  void dismissNotice() {
    if (mounted) state = state.copyWith(clearNotice: true);
  }

  @override
  void dispose() {
    _events?.cancel();
    _connection?.cancel();
    _positions?.cancel();
    // Socket milik `orderRealtimeProvider` (dipakai bersama layar chat).
    super.dispose();
  }
}

final activeOrderProvider = StateNotifierProvider.autoDispose
    .family<ActiveOrderController, ActiveOrderState, String>((ref, orderId) {
      final controller = ActiveOrderController(
        ref,
        ref.watch(driverRepositoryProvider),
        ref.watch(orderRealtimeProvider(orderId)),
        orderId,
      );

      unawaited(controller.start());
      return controller;
    });
