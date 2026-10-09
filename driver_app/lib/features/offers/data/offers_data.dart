import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/driver_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/realtime/ws_realtime_service.dart';
import '../../../core/repositories/driver_repository.dart';
import '../../active_order/data/active_order_data.dart';
import '../../auth/data/auth_controller.dart';

/// Daftar tawaran order yang sedang tampil untuk driver.
class OffersState {
  const OffersState({
    this.offers = const [],
    this.connection = RealtimeConnectionState.idle,
    this.loading = false,
    this.acceptingOrderId,
    this.decliningOrderId,
    this.errorMessage,
    this.notice,
  });

  final List<DriverOffer> offers;
  final RealtimeConnectionState connection;
  final bool loading;

  /// Order yang tombol Terima-nya sedang dikirim; tombol lain ikut dikunci supaya driver
  /// tidak menerima dua order sekaligus hanya karena menekan cepat.
  final String? acceptingOrderId;

  /// Order yang tombol Tolak-nya sedang dikirim — penguncian yang sama seperti [acceptingOrderId].
  final String? decliningOrderId;

  final String? errorMessage;

  /// Pesan sekali-tampil (`ORDER_TAKEN`, order hilang, akun belum aktif).
  final String? notice;

  bool isAccepting(String orderId) => acceptingOrderId == orderId;

  bool isDeclining(String orderId) => decliningOrderId == orderId;

  /// Ada aksi yang sedang dikirim untuk satu kartu: tombol kartu lain dikunci selama itu.
  bool get isBusy => acceptingOrderId != null || decliningOrderId != null;

  /// Tawaran dengan id ini; `null` kalau kartunya sudah tidak ada (mis. diambil orang lain).
  DriverOffer? byId(String orderId) {
    for (final offer in offers) {
      if (offer.id == orderId) return offer;
    }
    return null;
  }

  bool get isAcceptingAny => acceptingOrderId != null;

  /// Tawaran dengan jendela yang belum lewat; `null` di [DriverOffer.expiresAt] berarti tanpa
  /// jendela (mis. dari daftar), jadi selalu dianggap masih berlaku.
  List<DriverOffer> get unexpiredOffers {
    final now = DateTime.now();
    return offers
        .where((offer) => offer.expiresAt == null || offer.expiresAt!.isAfter(now))
        .toList(growable: false);
  }

  bool get isEmpty => offers.isEmpty && !loading;

  /// Tawaran diurutkan dari yang paling dekat ke titik jemput.
  ///
  /// Kanal feed dan snapshot datang dalam urutan berbeda, jadi urutannya ditentukan di sini
  /// supaya kartu teratas selalu yang paling menguntungkan untuk diambil. `null` (posisi
  /// driver belum diketahui server) diletakkan paling belakang, bukan dianggap 0 meter.
  List<DriverOffer> get sortedByPickupDistance {
    final sorted = [...offers];
    sorted.sort((a, b) {
      final da = a.distanceToPickupMeters;
      final db = b.distanceToPickupMeters;

      if (da == null && db == null) return _byCreatedAt(a, b);
      if (da == null) return 1;
      if (db == null) return -1;

      final byDistance = da.compareTo(db);
      return byDistance != 0 ? byDistance : _byCreatedAt(a, b);
    });
    return List.unmodifiable(sorted);
  }

  static int _byCreatedAt(DriverOffer a, DriverOffer b) {
    final ca = a.createdAt;
    final cb = b.createdAt;
    if (ca == null || cb == null) return 0;
    return ca.compareTo(cb);
  }

  /// Setiap bidang yang bisa hilang punya penanda `clear*` sendiri — bukan `null` sebagai
  /// nilai, karena `null` di sini berarti "jangan diubah" (pola `copyWith` yang sama dengan
  /// state order aktif dan chat).
  OffersState copyWith({
    List<DriverOffer>? offers,
    RealtimeConnectionState? connection,
    bool? loading,
    String? acceptingOrderId,
    bool clearAccepting = false,
    String? decliningOrderId,
    bool clearDeclining = false,
    String? errorMessage,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) {
    return OffersState(
      offers: offers ?? this.offers,
      connection: connection ?? this.connection,
      loading: loading ?? this.loading,
      acceptingOrderId: clearAccepting
          ? null
          : (acceptingOrderId ?? this.acceptingOrderId),
      decliningOrderId: clearDeclining
          ? null
          : (decliningOrderId ?? this.decliningOrderId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

/// Menjaga daftar tawaran tetap sinkron dengan server tanpa satu pun permintaan berkala:
/// snapshot sekali setiap kali kanal tersambung, lalu event yang mendorong perubahannya (§5.3).
class OffersController extends StateNotifier<OffersState> {
  OffersController({
    required this.repository,
    required this.realtime,
    required this.onAccepted,
    required this.onForcedOffline,
  }) : _enabled = true,
       super(const OffersState());

  /// Controller yang tidak menyentuh jaringan sama sekali — dipakai saat beranda tidak
  /// seharusnya memantau tawaran (Offline, atau sedang ada order aktif, §11).
  OffersController.disabled()
    : repository = null,
      realtime = null,
      onAccepted = null,
      onForcedOffline = null,
      _enabled = false,
      super(const OffersState());

  final DriverRepository? repository;
  final RealtimeService? realtime;
  final void Function(String orderId)? onAccepted;

  /// Dipanggil saat server mematikan Online sendiri (saldo di bawah batas): profil lokal
  /// harus ikut menjadi Offline, kalau tidak sakelar di beranda tetap menunjukkan Online
  /// padahal server sudah berhenti mengirim tawaran.
  final void Function()? onForcedOffline;

  /// `false` untuk [OffersController.disabled]: seluruh jalur jaringan dilewati, tetapi
  /// bentuk state-nya tetap sama supaya layar tidak perlu memeriksa dua jenis controller.
  final bool _enabled;

  StreamSubscription<DriverFeedEvent>? _events;
  StreamSubscription<RealtimeConnectionState>? _connection;

  /// Pengingat **lokal** kapan tawaran berjendela habis.
  ///
  /// Ini bukan polling ke server: server tetap yang menentukan (alarm + event `order.removed`).
  /// Jam di sini hanya jaring pengaman tampilan supaya kartu 15 detik benar-benar hilang tepat
  /// waktu walau event penghapusan terlambat atau terlewat saat kanal sempat putus.
  Timer? _expiryTimer;
  bool _started = false;

  Future<void> start() async {
    if (!_enabled || _started) return;
    _started = true;

    final feed = realtime!;
    _events = feed.offerEvents.listen(_onFeedEvent);
    _connection = feed.connectionState.listen(_onConnectionChange);

    await refresh();
  }

  /// Snapshot daftar tawaran (`GET /driver/orders/available`). Juga dipakai tombol
  /// "Coba lagi" — satu-satunya jalur yang boleh meminta daftar selain saat sambung.
  Future<void> refresh() async {
    if (!_enabled) return;

    state = state.copyWith(loading: state.offers.isEmpty, clearError: true);

    try {
      final offers = await repository!.availableOrders();
      if (!mounted) return;

      // Daftar server menggantikan isi lokal: ini snapshot, bukan tambahan. Kartu yang
      // sudah diambil orang lain memang harus hilang.
      state = state.copyWith(offers: offers, loading: false, clearError: true);
      _scheduleExpiry();
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  void _onConnectionChange(RealtimeConnectionState connection) {
    if (!mounted) return;
    state = state.copyWith(connection: connection);

    // Kanal tidak menyimpan riwayat → satu snapshot tiap kali tersambung (aturan §3.1).
    if (connection == RealtimeConnectionState.connected) unawaited(refresh());
  }

  void _onFeedEvent(DriverFeedEvent event) {
    if (!mounted) return;

    switch (event) {
      case OfferAvailableEvent(:final offer):
        state = state.copyWith(offers: _upsert(offer));
      case OfferRemovedEvent(:final orderId):
        state = state.copyWith(offers: _without(orderId));
      case ForcedOfflineEvent():
        // Kartu yang tersisa tidak akan pernah bisa diambil lagi; alasannya sendiri sudah
        // terbaca dari saldo di beranda (`_OfflineHint`), jadi tidak perlu pesan sekali-tampil
        // yang bisa hilang bersama provider ini.
        state = state.copyWith(offers: const []);
        onForcedOffline?.call();
    }

    _scheduleExpiry();
  }

  /// Mengambil satu tawaran. `true` = server menerimanya dan order menjadi milik driver.
  Future<bool> accept(DriverOffer offer) async {
    if (!_enabled || state.acceptingOrderId != null) return false;

    state = state.copyWith(acceptingOrderId: offer.id, clearError: true, clearNotice: true);

    try {
      final order = await repository!.acceptOrder(offer.id);
      if (!mounted) return false;

      state = state.copyWith(offers: _without(offer.id), clearAccepting: true);
      _scheduleExpiry();
      onAccepted?.call(order.id);
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;

      // Tawaran yang sudah tidak bisa diambil harus **hilang** dari daftar, bukan sekadar
      // memunculkan pesan: kalau tidak, driver akan menekan tombol yang sama berulang kali
      // dan menganggap aplikasinya rusak.
      final outcome = offerAcceptOutcome(error.code);

      state = state.copyWith(
        offers: outcome.gone ? _without(offer.id) : state.offers,
        clearAccepting: true,
        notice: outcome.notice,
        errorMessage: outcome.gone ? null : error.message,
      );
      _scheduleExpiry();
      return false;
    }
  }

  /// Menolak satu tawaran. Kartunya langsung hilang — server mencatat penolakan itu supaya
  /// order yang sama tidak ditawari lagi ke driver ini.
  Future<void> decline(DriverOffer offer) async {
    if (!_enabled || state.isBusy) return;

    state = state.copyWith(decliningOrderId: offer.id, clearError: true, clearNotice: true);

    try {
      await repository!.declineOrder(offer.id);
      if (!mounted) return;

      state = state.copyWith(offers: _without(offer.id), clearDeclining: true);
      _scheduleExpiry();
    } on ApiException catch (error) {
      if (!mounted) return;

      // Sama seperti Terima: kartu yang sudah tidak bisa diambil harus hilang, bukan
      // memunculkan pesan yang membuat driver menekan tombol yang sama berulang kali.
      final outcome = offerDeclineOutcome(error.code);

      state = state.copyWith(
        offers: outcome.gone ? _without(offer.id) : state.offers,
        clearDeclining: true,
        notice: outcome.notice,
        errorMessage: outcome.gone ? null : error.message,
      );
      _scheduleExpiry();
    }
  }

  /// Menyetel ulang pengingat ke jendela tawaran terdekat (satu timer, bukan satu per kartu).
  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    _expiryTimer = null;

    DateTime? soonest;
    for (final offer in state.offers) {
      final at = offer.expiresAt;
      if (at == null) continue;
      if (soonest == null || at.isBefore(soonest)) soonest = at;
    }

    if (soonest == null) return;

    final delay = soonest.difference(DateTime.now());
    // Jendela yang sudah lewat dibersihkan segera (delay nol), bukan menunggu timer negatif.
    _expiryTimer = Timer(delay.isNegative ? Duration.zero : delay, _dropExpired);
  }

  /// Membuang kartu yang jendelanya sudah lewat, lalu menjadwalkan jendela berikutnya.
  void _dropExpired() {
    if (!mounted) return;

    final next = state.unexpiredOffers;
    if (next.length != state.offers.length) {
      state = state.copyWith(offers: List.unmodifiable(next));
    }

    _scheduleExpiry();
  }

  void dismissNotice() {
    if (mounted) state = state.copyWith(clearNotice: true);
  }

  /// Menambahkan atau mengganti kartu berdasarkan id (event boleh datang berulang).
  List<DriverOffer> _upsert(DriverOffer offer) {
    final index = state.offers.indexWhere((existing) => existing.id == offer.id);

    final next = [...state.offers];
    if (index >= 0) {
      next[index] = offer;
    } else {
      next.add(offer);
    }

    return List.unmodifiable(next);
  }

  List<DriverOffer> _without(String orderId) =>
      List.unmodifiable(state.offers.where((offer) => offer.id != orderId));

  @override
  void dispose() {
    _events?.cancel();
    _connection?.cancel();
    _expiryTimer?.cancel();
    super.dispose();
  }
}

/// Dampak satu kode galat server terhadap kartu tawaran: apakah kartunya harus **hilang** dari
/// daftar, dan pesan apa yang ditampilkan. Dipisah sebagai fungsi murni supaya pemetaannya bisa
/// diuji tanpa jaringan (dan supaya kode galat baru tidak diam-diam jatuh ke perilaku lama).
class OfferAcceptOutcome {
  const OfferAcceptOutcome({required this.gone, this.notice});

  /// `true` bila kartu tidak boleh lagi ditawarkan (sudah diambil, status berubah, di luar
  /// jangkauan, atau sudah tidak ada).
  final bool gone;

  final String? notice;
}

/// Satu-satunya tempat kode galat `decline` diterjemahkan menjadi perilaku kartu.
///
/// Menolak order yang sudah tidak ada/sudah diambil bukan kesalahan pengguna: kartunya hilang
/// tanpa pesan merah. Akun belum aktif tetap mempertahankan kartu (ordernya masih ada).
OfferAcceptOutcome offerDeclineOutcome(String? code) {
  switch (code) {
    case 'NOT_FOUND':
      return const OfferAcceptOutcome(gone: true, notice: 'Order itu sudah tidak ada.');
    case 'ORDER_INVALID_STATUS':
      return const OfferAcceptOutcome(gone: true, notice: 'Order itu sudah tidak bisa diambil.');
    case 'DRIVER_NOT_ACTIVE':
      return const OfferAcceptOutcome(
        gone: false,
        notice: 'Akunmu belum aktif sehingga belum bisa menolak order.',
      );
    default:
      return const OfferAcceptOutcome(gone: false);
  }
}

/// Satu-satunya tempat kode galat `accept` diterjemahkan menjadi perilaku kartu.
///
/// `ORDER_OUT_OF_RANGE` sengaja **hilang** seperti `ORDER_TAKEN`: server menolaknya karena jarak,
/// dan menekan ulang tombol yang sama tidak akan pernah berhasil.
/// Sebaliknya `DRIVER_POSITION_UNKNOWN`/`STALE` **tidak** menghilangkan kartu — ordernya masih
/// dalam jangkauan, hanya posisi driver yang belum layak; setelah lokasi terkirim, tombolnya
/// bekerja lagi.
OfferAcceptOutcome offerAcceptOutcome(String? code) {
  switch (code) {
    case 'ORDER_TAKEN':
      return const OfferAcceptOutcome(
        gone: true,
        notice: 'Kecepatan, order itu sudah diambil driver lain.',
      );
    case 'ORDER_INVALID_STATUS':
      return const OfferAcceptOutcome(
        gone: true,
        notice: 'Order itu sudah tidak bisa diambil.',
      );
    case 'NOT_FOUND':
      return const OfferAcceptOutcome(gone: true, notice: 'Order itu sudah tidak ada.');
    case 'ORDER_OUT_OF_RANGE':
      return const OfferAcceptOutcome(
        gone: true,
        notice: 'Order itu di luar jangkauan radiusmu.',
      );
    case 'DRIVER_NOT_ACTIVE':
      return const OfferAcceptOutcome(
        gone: false,
        notice: 'Akunmu belum aktif sehingga belum bisa menerima order.',
      );
    case 'DRIVER_POSITION_UNKNOWN':
      return const OfferAcceptOutcome(
        gone: false,
        notice: 'Posisi kamu belum diketahui. Aktifkan lokasi lalu coba lagi.',
      );
    case 'DRIVER_POSITION_STALE':
      return const OfferAcceptOutcome(
        gone: false,
        notice: 'Posisi kamu sudah lama tidak diperbarui. Tunggu sebentar lalu coba lagi.',
      );
    default:
      return const OfferAcceptOutcome(gone: false);
  }
}

/// Tawaran hanya dipantau saat **Online dan tanpa order aktif** (§11).
///
/// Syaratnya dipakai sebagai kunci `family`: begitu keadaan berubah menjadi "tidak perlu
/// memantau", provider lama dibuang — socket feed ikut tertutup tanpa logika tambahan di
/// dalam controller. Itulah sebabnya kuncinya `bool`, bukan `void`.
final offersProvider = StateNotifierProvider.autoDispose.family<OffersController, OffersState, bool>(
  (ref, enabled) {
    if (!enabled) return OffersController.disabled();

    final controller = OffersController(
      repository: ref.watch(driverRepositoryProvider),
      realtime: ref.watch(driverOffersRealtimeProvider),
      onAccepted: (orderId) => ref.read(activeOrderIdProvider.notifier).set(orderId),
      onForcedOffline: () => ref.read(authControllerProvider.notifier).markOffline(),
    );

    // Ketukan notifikasi tawaran memicu snapshot diambil ulang (`docs/phase2_notifikasi.md`
    // §3). Saat provider ini baru dibuat, `start()` memang sudah memulai satu snapshot; sinyal
    // ini melengkapi kasus provider sudah hidup dengan isi daftar lama — kartu yang dirujuk
    // notifikasi bisa saja sempat hilang karena jendela tawarannya lewat.
    final tapped = ref.watch(pushNotificationsProvider).orderTapped.listen((_) {
      unawaited(controller.refresh());
    });
    ref.onDispose(tapped.cancel);

    unawaited(controller.start());
    return controller;
  },
);
