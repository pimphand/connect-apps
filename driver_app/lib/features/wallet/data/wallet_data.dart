import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/driver_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../../core/repositories/driver_repository.dart';

/// Ukuran satu halaman mutasi saldo.
///
/// Lebih kecil dari halaman order (20) karena barisnya berupa angka dan tanggal: satu layar
/// penuh sudah cukup untuk menjawab "saldo saya berubah karena apa".
const walletLedgerPageSize = 20;

/// Saldo + mutasi dompet driver.
///
/// Dibaca sebagai reaksi atas tindakan pengguna (layar dibuka, tombol refresh, tombol
/// "muat lebih banyak") — tidak ada timer yang membacanya berkala (§5.3).
class WalletState {
  const WalletState({
    this.wallet,
    this.entries = const [],
    this.loading = true,
    this.loadingOlder = false,
    this.hasMore = false,
    this.cursor,
    this.errorMessage,
  });

  /// `null` selama pembacaan pertama belum selesai.
  final DriverWallet? wallet;
  final List<DriverLedgerEntry> entries;
  final bool loading;
  final bool loadingOlder;
  final bool hasMore;
  final String? cursor;
  final String? errorMessage;

  int get balance => wallet?.balance ?? 0;

  bool get canTopUp => wallet?.topUpAvailable ?? false;

  WalletState copyWith({
    DriverWallet? wallet,
    List<DriverLedgerEntry>? entries,
    bool? loading,
    bool? loadingOlder,
    bool? hasMore,
    String? cursor,
    String? errorMessage,
    bool clearError = false,
  }) {
    return WalletState(
      wallet: wallet ?? this.wallet,
      entries: entries ?? this.entries,
      loading: loading ?? this.loading,
      loadingOlder: loadingOlder ?? this.loadingOlder,
      hasMore: hasMore ?? this.hasMore,
      cursor: cursor ?? this.cursor,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class WalletController extends StateNotifier<WalletState> {
  WalletController(this._repository) : super(const WalletState());

  final DriverRepository _repository;

  /// Membaca ulang saldo + halaman pertama mutasi.
  Future<void> refresh() async {
    state = state.copyWith(loading: state.wallet == null, clearError: true);

    try {
      // Saldo dan mutasinya dibaca berurutan, bukan bersamaan: keduanya menggambarkan dompet
      // yang sama, dan angka yang tampil harus berasal dari pembacaan yang urut.
      final wallet = await _repository.getWallet();
      if (!mounted) return;
      state = state.copyWith(wallet: wallet);

      final page = await _repository.listWalletLedger(limit: walletLedgerPageSize);
      if (!mounted) return;

      state = state.copyWith(
        entries: page.items,
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        loading: false,
        clearError: true,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  /// Halaman mutasi berikutnya (yang lebih lama).
  Future<void> loadOlder() async {
    final cursor = state.cursor;
    if (cursor == null || state.loadingOlder) return;

    state = state.copyWith(loadingOlder: true, clearError: true);

    try {
      final page = await _repository.listWalletLedger(
        cursor: cursor,
        limit: walletLedgerPageSize,
      );
      if (!mounted) return;

      state = state.copyWith(
        entries: [...state.entries, ...page.items],
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        loadingOlder: false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loadingOlder: false, errorMessage: error.message);
    }
  }
}

final walletProvider = StateNotifierProvider.autoDispose<WalletController, WalletState>((ref) {
  final controller = WalletController(ref.watch(driverRepositoryProvider));
  unawaited(controller.refresh());

  // Saldo bisa bertambah tanpa driver menyentuh aplikasinya: notifikasi gateway yang terlambat,
  // atau staf menekan **Sinkronkan** di dashboard. Server mengabarkannya lewat push, dan begitu
  // kabar itu tiba dompet dibaca sekali lagi — reaksi atas satu peristiwa, bukan pembacaan
  // berkala (§5.3). Tanpa ini, beranda terus menampilkan saldo lama sampai dibuka ulang.
  final updates = ref.watch(pushNotificationsProvider).walletUpdated.listen((_) {
    unawaited(controller.refresh());
  });
  ref.onDispose(updates.cancel);

  return controller;
});

/// Alur top up satu kali jalan: ajukan nominal → bayar di halaman gateway → periksa hasilnya.
class TopUpState {
  const TopUpState({
    this.submitting = false,
    this.checking = false,
    this.intent,
    this.errorMessage,
    this.notice,
  });

  final bool submitting;
  final bool checking;

  /// Niat yang sedang berjalan; `null` selama nominalnya belum diajukan.
  final DriverTopUpIntent? intent;

  final String? errorMessage;

  /// Pesan sekali-tampil (mis. "Pembayaran belum masuk").
  final String? notice;

  /// Saldo sudah bertambah — hasil akhir yang dicari.
  bool get isPaid => intent?.status.isPaid ?? false;

  /// Masih menunggu pembayaran: halaman gateway boleh dibuka lagi.
  bool get awaitingPayment => intent?.hasPaymentPage ?? false;

  TopUpState copyWith({
    bool? submitting,
    bool? checking,
    DriverTopUpIntent? intent,
    String? errorMessage,
    String? notice,
    bool clearError = false,
    bool clearNotice = false,
  }) {
    return TopUpState(
      submitting: submitting ?? this.submitting,
      checking: checking ?? this.checking,
      intent: intent ?? this.intent,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

class TopUpController extends StateNotifier<TopUpState> {
  TopUpController(this._repository) : super(const TopUpState());

  final DriverRepository _repository;

  /// Mengajukan nominal top up. Mengembalikan `true` kalau halaman pembayarannya siap dibuka.
  ///
  /// Saldo **belum** bertambah di sini: yang bertambah adalah tagihan. Perubahannya baru
  /// terjadi setelah gateway mengabarkan pembayarannya diterima.
  Future<bool> submit(int amount) async {
    if (state.submitting) return false;

    state = state.copyWith(submitting: true, clearError: true, clearNotice: true);

    try {
      final intent = await _repository.createTopUp(amount);
      if (!mounted) return false;

      state = state.copyWith(submitting: false, intent: intent);
      return intent.paymentUrl != null;
    } on ApiException catch (error) {
      if (!mounted) return false;
      state = state.copyWith(submitting: false, errorMessage: _messageFor(error));
      return false;
    }
  }

  /// Memeriksa status niat yang sedang berjalan.
  ///
  /// Dipanggil saat pengguna kembali dari halaman pembayaran atau menekan "Cek status" —
  /// sekali per tindakan, bukan dengan timer.
  Future<void> check() async {
    final intent = state.intent;
    if (intent == null || state.checking) return;
    if (intent.status.isPaid) return;

    state = state.copyWith(checking: true, clearError: true, clearNotice: true);

    try {
      final updated = await _repository.getTopUp(intent.id);
      if (!mounted) return;

      state = state.copyWith(
        checking: false,
        intent: updated,
        // Lompatan status yang penting bagi pengguna: kalau ternyata masih menunggu, itu
        // perlu dikatakan — bukan dibiarkan tampak seperti tidak terjadi apa-apa.
        notice: updated.status.isPaid ? null : 'Pembayaran belum masuk. Coba lagi setelah membayar.',
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(checking: false, errorMessage: error.message);
    }
  }

  /// Membuka niat baru dengan nominal berbeda (setelah selesai atau gagal).
  void reset() => state = const TopUpState();

  void dismissNotice() {
    if (mounted && state.notice != null) state = state.copyWith(clearNotice: true);
  }

  /// Kegagalan yang bisa dijelaskan pengguna diterjemahkan di sini; sisanya memakai pesan
  /// server apa adanya (sudah bahasa Indonesia).
  String _messageFor(ApiException error) => switch (error.code) {
    'PAYMENT_GATEWAY_UNAVAILABLE' => 'Top up sedang tidak tersedia. Coba lagi nanti.',
    'RATE_LIMITED' => 'Terlalu banyak percobaan. Tunggu sebentar.',
    'PAYMENT_GATEWAY_ERROR' => 'Halaman pembayaran gagal dibuat. Coba lagi nanti.',
    // Kredensial ditolak tidak akan berubah kalau diulang; jangan tawarkan "coba lagi".
    'PAYMENT_GATEWAY_AUTH_FAILED' => 'Top up belum bisa diproses. Hubungi admin.',
    _ => error.message,
  };
}

final topUpProvider = StateNotifierProvider.autoDispose<TopUpController, TopUpState>(
  (ref) => TopUpController(ref.watch(driverRepositoryProvider)),
);
