import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/repositories/driver_repository.dart';

/// Ukuran satu halaman riwayat.
///
/// Lebih kecil dari daftar tawaran karena riwayat digulir manusia, bukan mesin: satu halaman
/// yang cukup mengisi dua layar membuat waktu tunggu gulir berikutnya tetap terasa pendek.
const historyPageSize = 20;

/// Filter daftar riwayat (§10.5).
///
/// Nilainya dipetakan ke parameter `status` endpoint order driver; `all` sengaja menjadi
/// satuan yang berarti "jangan kirim parameter", bukan daftar semua status yang harus
/// dihitung klien.
enum HistoryFilter { all, completed, cancelled }

extension HistoryFilterX on HistoryFilter {
  String get label => switch (this) {
    HistoryFilter.all => 'Semua',
    HistoryFilter.completed => 'Selesai',
    HistoryFilter.cancelled => 'Dibatalkan',
  };

  /// `null` = tanpa filter (server mengirim seluruh order milik driver).
  OrderStatus? get status => switch (this) {
    HistoryFilter.all => null,
    HistoryFilter.completed => OrderStatus.completed,
    HistoryFilter.cancelled => OrderStatus.cancelled,
  };
}

class HistoryState {
  const HistoryState({
    this.orders = const [],
    this.filter = HistoryFilter.all,
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = false,
    this.cursor,
    this.errorMessage,
  });

  final List<ApiOrder> orders;
  final HistoryFilter filter;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;

  /// Kursor halaman berikutnya (`next_cursor`); `null` = tidak ada lagi.
  final String? cursor;
  final String? errorMessage;

  bool get isEmpty => orders.isEmpty && !loading && errorMessage == null;

  HistoryState copyWith({
    List<ApiOrder>? orders,
    HistoryFilter? filter,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    String? cursor,
    bool clearCursor = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HistoryState(
      orders: orders ?? this.orders,
      filter: filter ?? this.filter,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      hasMore: hasMore ?? this.hasMore,
      cursor: clearCursor ? null : (cursor ?? this.cursor),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Riwayat perjalanan driver: halaman pertama saat layar dibuka, sisanya saat digulir.
///
/// Aturan §5.3 tetap dipegang — tidak ada pembacaan berkala. Yang ada hanyalah satu permintaan
/// halaman pertama (dan sekali lagi saat filter berubah), lalu halaman berikutnya **hanya**
/// ketika pengguna benar-benar menggulir sampai ujung daftar.
class HistoryController extends StateNotifier<HistoryState> {
  HistoryController(this._repository) : super(const HistoryState()) {
    unawaited(refresh());
  }

  final DriverRepository _repository;

  /// Mengambil ulang halaman pertama. Juga dipakai tombol "Coba lagi" dan saat filter berganti.
  Future<void> refresh() async {
    state = state.copyWith(loading: true, clearError: true, clearCursor: true);

    try {
      final page = await _repository.listOrders(
        status: state.filter.status,
        limit: historyPageSize,
      );
      if (!mounted) return;

      state = state.copyWith(
        // Halaman pertama **menggantikan** isi lama: kalau ditambahkan, filter yang berubah
        // akan menumpuk hasil lama dan baru dalam satu daftar.
        orders: page.items,
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loading: false,
        loadingMore: false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  /// Halaman berikutnya (`?cursor=`). Aman dipanggil berkali-kali: percobaan yang sedang
  /// berjalan atau daftar yang sudah habis langsung diabaikan.
  Future<void> loadMore() async {
    final cursor = state.cursor;
    if (cursor == null || state.loadingMore || state.loading || !state.hasMore) return;

    state = state.copyWith(loadingMore: true, clearError: true);

    try {
      final page = await _repository.listOrders(
        status: state.filter.status,
        cursor: cursor,
        limit: historyPageSize,
      );
      if (!mounted) return;

      // Server menjamin kursor maju; kalau sebuah order muncul di dua halaman (mis. statusnya
      // berubah di tengah pengambilan), id yang sudah ada tidak diduplikasi.
      final known = {for (final order in state.orders) order.id};
      final appended = [
        ...state.orders,
        ...page.items.where((order) => known.add(order.id)),
      ];

      state = state.copyWith(
        orders: appended,
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loadingMore: false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      // Daftar yang sudah tampil tidak dibuang hanya karena satu halaman gagal dimuat.
      state = state.copyWith(loadingMore: false, errorMessage: error.message);
    }
  }

  /// Mengganti filter; daftar langsung dikosongkan supaya tidak ada sisa hasil lama
  /// yang sempat terlihat di bawah chip yang baru.
  void setFilter(HistoryFilter filter) {
    if (state.filter == filter) return;

    state = HistoryState(filter: filter);
    unawaited(refresh());
  }
}

final historyProvider = StateNotifierProvider.autoDispose<HistoryController, HistoryState>(
  (ref) => HistoryController(ref.watch(driverRepositoryProvider)),
);

/// Detail satu order riwayat (`GET /api/v1/driver/orders/{id}`).
///
/// Dipisah dari [historyProvider] karena halaman detail bisa dibuka langsung (mis. dari
/// tautan) tanpa daftar riwayatnya pernah dimuat; ia hanya perlu satu order.
final historyDetailProvider = FutureProvider.autoDispose.family<ApiOrder, String>((
  ref,
  orderId,
) {
  return ref.watch(driverRepositoryProvider).getOrder(orderId);
});
