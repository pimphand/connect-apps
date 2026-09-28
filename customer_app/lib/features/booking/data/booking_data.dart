import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/maps/map_types.dart';
import '../../../core/models/models.dart';
import '../../../core/repositories/booking_repository.dart';

/// Booking screen state.
enum BookingStatus {
  idle,
  selectingLocation,
  calculatingFare,
  readyToOrder,
  creatingOrder,
  error,
}

class BookingState {
  const BookingState({
    this.status = BookingStatus.idle,
    this.pickup,
    this.destination,
    this.selectedServiceId = 'ojek',
    this.fareEstimate,
    this.selectedPaymentMethodId = 'cash',
    this.selectedVoucherId,
    this.errorMessage,
  });

  final BookingStatus status;
  final LocationResult? pickup;
  final LocationResult? destination;
  final String selectedServiceId;
  final FareEstimate? fareEstimate;
  final String selectedPaymentMethodId;
  final String? selectedVoucherId;
  final String? errorMessage;

  bool get canOrder =>
      pickup != null &&
      destination != null &&
      fareEstimate != null &&
      status == BookingStatus.readyToOrder;

  int get totalFare => fareEstimate?.totalFare ?? 0;

  BookingState copyWith({
    BookingStatus? status,
    LocationResult? pickup,
    LocationResult? destination,
    bool clearPickup = false,
    bool clearDestination = false,
    String? selectedServiceId,
    FareEstimate? fareEstimate,
    bool clearFare = false,
    String? selectedPaymentMethodId,
    String? selectedVoucherId,
    bool clearVoucher = false,
    String? errorMessage,
  }) {
    return BookingState(
      status: status ?? this.status,
      pickup: clearPickup ? null : (pickup ?? this.pickup),
      destination:
          clearDestination ? null : (destination ?? this.destination),
      selectedServiceId: selectedServiceId ?? this.selectedServiceId,
      fareEstimate: clearFare ? null : (fareEstimate ?? this.fareEstimate),
      selectedPaymentMethodId:
          selectedPaymentMethodId ?? this.selectedPaymentMethodId,
      selectedVoucherId:
          clearVoucher ? null : (selectedVoucherId ?? this.selectedVoucherId),
      errorMessage: errorMessage,
    );
  }
}

/// Notifier for booking state.
class BookingNotifier extends StateNotifier<BookingState> {
  BookingNotifier(this._repository) : super(const BookingState());

  final BookingRepository _repository;

  void setPickup(LocationResult location) {
    state = state.copyWith(pickup: location);
    _recalculateFare();
  }

  void setDestination(LocationResult location) {
    state = state.copyWith(destination: location);
    _recalculateFare();
  }

  void selectPaymentMethod(String methodId) {
    state = state.copyWith(selectedPaymentMethodId: methodId);
  }

  void selectVoucher(String? voucherId) {
    if (voucherId == null) {
      state = state.copyWith(clearVoucher: true);
    } else {
      state = state.copyWith(selectedVoucherId: voucherId);
    }
  }

  Future<void> _recalculateFare() async {
    if (state.pickup == null || state.destination == null) return;

    state = state.copyWith(status: BookingStatus.calculatingFare);

    try {
      final fare = await _repository.calculateFare(
        pickup: LocationPoint(
          latitude: state.pickup!.latitude,
          longitude: state.pickup!.longitude,
          address: state.pickup!.address,
        ),
        destination: LocationPoint(
          latitude: state.destination!.latitude,
          longitude: state.destination!.longitude,
          address: state.destination!.address,
        ),
        serviceId: state.selectedServiceId,
        paymentMethodId: state.selectedPaymentMethodId,
      );

      state = state.copyWith(
        status: BookingStatus.readyToOrder,
        fareEstimate: fare,
      );
    } catch (e) {
      state = state.copyWith(
        status: BookingStatus.error,
        errorMessage: 'Gagal menghitung tarif',
      );
    }
  }

  Future<Order?> createOrder() async {
    if (!state.canOrder) return null;

    state = state.copyWith(status: BookingStatus.creatingOrder);

    try {
      final order = await _repository.createOrder(
        pickup: LocationPoint(
          latitude: state.pickup!.latitude,
          longitude: state.pickup!.longitude,
          address: state.pickup!.address,
        ),
        destination: LocationPoint(
          latitude: state.destination!.latitude,
          longitude: state.destination!.longitude,
          address: state.destination!.address,
        ),
        serviceId: state.selectedServiceId,
        paymentMethodId: state.selectedPaymentMethodId,
        voucherId: state.selectedVoucherId,
      );

      return order;
    } catch (e) {
      state = state.copyWith(
        status: BookingStatus.error,
        errorMessage: 'Gagal membuat pesanan',
      );
      return null;
    }
  }

  void reset() {
    state = const BookingState();
  }
}

final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  throw UnimplementedError('bookingRepositoryProvider must be overridden');
});

final bookingProvider =
    StateNotifierProvider<BookingNotifier, BookingState>((ref) {
  final repo = ref.watch(bookingRepositoryProvider);
  return BookingNotifier(repo);
});
