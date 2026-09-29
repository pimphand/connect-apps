import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/maps/map_service.dart';
import '../../../core/maps/map_types.dart';
import '../../../core/models/api_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/idempotency.dart';
import '../../../core/repositories/booking_repository.dart';

/// Booking screen state.
enum BookingStatus {
  idle,
  selectingLocation,
  loadingOptions,
  calculatingFare,
  readyToOrder,
  creatingOrder,
  error,
}

class BookingState {
  const BookingState({
    this.status = BookingStatus.idle,
    this.serviceType = 'ojek',
    this.pickup,
    this.drop,
    this.estimate,
    this.paymentMethods = const [],
    this.selectedPaymentMethodId = 'cash',
    this.vouchers = const [],
    this.voucherCode,
    this.previewRoute = const [],
    this.idempotencyKey,
    this.errorMessage,
  });

  final BookingStatus status;
  final String serviceType;
  final ApiLocation? pickup;
  final ApiLocation? drop;
  final ApiFareEstimate? estimate;
  final List<ApiPaymentMethod> paymentMethods;
  final String selectedPaymentMethodId;
  final List<ApiVoucher> vouchers;
  final String? voucherCode;

  /// Geometri pratinjau dari OSRM untuk digambar di peta Leaflet.
  final List<ApiRoutePoint> previewRoute;

  /// Dibuat sekali per percobaan order; dipakai ulang saat retry supaya tidak dobel.
  final String? idempotencyKey;
  final String? errorMessage;

  bool get hasRoutePoints => pickup != null && drop != null;

  bool get canOrder =>
      pickup != null &&
      drop != null &&
      estimate != null &&
      status == BookingStatus.readyToOrder;

  int get total => estimate?.total ?? 0;

  BookingState copyWith({
    BookingStatus? status,
    String? serviceType,
    ApiLocation? pickup,
    ApiLocation? drop,
    ApiFareEstimate? estimate,
    List<ApiPaymentMethod>? paymentMethods,
    String? selectedPaymentMethodId,
    List<ApiVoucher>? vouchers,
    String? voucherCode,
    bool clearVoucher = false,
    List<ApiRoutePoint>? previewRoute,
    String? idempotencyKey,
    bool clearIdempotencyKey = false,
    String? errorMessage,
  }) {
    return BookingState(
      status: status ?? this.status,
      serviceType: serviceType ?? this.serviceType,
      pickup: pickup ?? this.pickup,
      drop: drop ?? this.drop,
      estimate: estimate ?? this.estimate,
      paymentMethods: paymentMethods ?? this.paymentMethods,
      selectedPaymentMethodId: selectedPaymentMethodId ?? this.selectedPaymentMethodId,
      vouchers: vouchers ?? this.vouchers,
      voucherCode: clearVoucher ? null : (voucherCode ?? this.voucherCode),
      previewRoute: previewRoute ?? this.previewRoute,
      idempotencyKey: clearIdempotencyKey ? null : (idempotencyKey ?? this.idempotencyKey),
      errorMessage: errorMessage,
    );
  }
}

/// Controller booking: tarif & rute dihitung server/app, pembuatan order idempoten.
class BookingController extends StateNotifier<BookingState> {
  BookingController(this._repository, this._mapService) : super(const BookingState());

  final BookingRepository _repository;
  final MapService _mapService;

  void start(String serviceType, {ApiLocation? destination}) {
    state = BookingState(serviceType: serviceType, drop: destination);
    loadOptions();
  }

  void setPickup(ApiLocation location) {
    state = state.copyWith(pickup: location, status: BookingStatus.selectingLocation);
    _recalculate();
  }

  void setDrop(ApiLocation location) {
    state = state.copyWith(drop: location, status: BookingStatus.selectingLocation);
    _recalculate();
  }

  void selectPaymentMethod(String methodId) {
    state = state.copyWith(selectedPaymentMethodId: methodId);
  }

  Future<void> selectVoucher(String? code) async {
    state = code == null
        ? state.copyWith(clearVoucher: true)
        : state.copyWith(voucherCode: code);
    await _recalculate();
  }

  /// Metode bayar & voucher diambil sekali saat layar dibuka.
  Future<void> loadOptions() async {
    state = state.copyWith(status: BookingStatus.loadingOptions);

    try {
      final methods = await _repository.getPaymentMethods();
      state = state.copyWith(
        paymentMethods: methods,
        // Hanya turunkan status dari `loadingOptions`. Kalau tarif sudah selesai
        // dihitung lebih dulu (mis. titik jemput dari GPS langsung dapat tujuan),
        // status itu tidak boleh direset — kalau tidak, tombol "Pesan sekarang"
        // ikut terkunci sampai ada aksi lain.
        status: state.status == BookingStatus.loadingOptions
            ? BookingStatus.idle
            : state.status,
        selectedPaymentMethodId: methods.any((m) => m.id == state.selectedPaymentMethodId)
            ? state.selectedPaymentMethodId
            : (methods.firstWhere((m) => m.available, orElse: () => methods.first).id),
      );
    } on ApiException catch (error) {
      state = state.copyWith(status: BookingStatus.error, errorMessage: error.message);
    }
  }

  /// Estimasi tarif (`POST /fare/estimate`) + geometri pratinjau dari OSRM.
  Future<void> _recalculate() async {
    final pickup = state.pickup;
    final drop = state.drop;
    if (pickup == null || drop == null) return;

    state = state.copyWith(status: BookingStatus.calculatingFare, errorMessage: null);

    try {
      // Tarif resmi selalu dari server; jarak dihitung server dari koordinat.
      final estimate = await _repository.calculateFare(
        pickup: pickup,
        drop: drop,
        serviceType: state.serviceType,
        voucherCode: state.voucherCode,
      );

      final vouchers = await _repository.getAvailableVouchers(fare: estimate.subtotal);

      // Garis di peta hanya pratinjau visual — server tetap menghitung ulang.
      final preview = await _mapService.getRoute(
        origin: LocationResult(
          latitude: pickup.lat,
          longitude: pickup.lng,
          address: pickup.address,
        ),
        destination: LocationResult(
          latitude: drop.lat,
          longitude: drop.lng,
          address: drop.address,
        ),
      );

      state = state.copyWith(
        status: BookingStatus.readyToOrder,
        estimate: estimate,
        vouchers: vouchers,
        previewRoute: preview.points
            .map((point) => ApiRoutePoint(lat: point.latitude, lng: point.longitude))
            .toList(growable: false),
      );
    } on ApiException catch (error) {
      state = state.copyWith(status: BookingStatus.error, errorMessage: error.message);
    } catch (_) {
      state = state.copyWith(
        status: BookingStatus.error,
        errorMessage: 'Gagal menghitung tarif',
      );
    }
  }

  /// Membuat order. Mengembalikan `null` bila gagal (pesan ada di state).
  Future<ApiOrder?> createOrder() async {
    final pickup = state.pickup;
    final drop = state.drop;
    if (pickup == null || drop == null || !state.canOrder) return null;

    // Satu key per percobaan order. Kalau percobaan sebelumnya gagal karena
    // jaringan (tanpa respons), key yang sama dipakai lagi di percobaan berikutnya
    // supaya server mengenali retry dan tidak membuat order kedua.
    final key = state.idempotencyKey ?? newIdempotencyKey('order');
    state = state.copyWith(
      status: BookingStatus.creatingOrder,
      errorMessage: null,
      idempotencyKey: key,
    );

    try {
      final order = await _repository.createOrder(
        pickup: pickup,
        drop: drop,
        serviceType: state.serviceType,
        paymentMethod: state.selectedPaymentMethodId,
        voucherCode: state.voucherCode,
        idempotencyKey: key,
      );

      // Order sudah ada di server: key tidak boleh dipakai lagi.
      state = state.copyWith(
        status: BookingStatus.readyToOrder,
        clearIdempotencyKey: true,
      );
      return order;
    } on ApiException catch (error) {
      state = state.copyWith(
        status: BookingStatus.error,
        // Respons yang sampai ke klien = keputusan final server → key hangus.
        clearIdempotencyKey: !error.isNetworkFailure,
        errorMessage: error.code == 'ACTIVE_ORDER_EXISTS'
            ? 'Masih ada pesanan berjalan. Selesaikan atau batalkan dulu.'
            : error.message,
      );
      return null;
    }
  }

  /// Coba lagi setelah gagal: muat ulang opsi dan hitung ulang tarif **tanpa**
  /// membuang titik jemput/tujuan yang sudah dipilih pengguna.
  Future<void> retry() async {
    if (state.paymentMethods.isEmpty) await loadOptions();
    if (state.pickup != null && state.drop != null) await _recalculate();
  }
}

final bookingProvider = StateNotifierProvider.autoDispose<BookingController, BookingState>((
  ref,
) {
  return BookingController(
    ref.watch(bookingRepositoryProvider),
    ref.watch(mapServiceProvider),
  );
});
