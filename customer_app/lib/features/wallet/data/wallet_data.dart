import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/customer_wallet_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../../core/repositories/wallet_repository.dart';

/// Saldo dompet penumpang.
///
/// Dibaca sebagai reaksi atas tindakan pengguna (layar isi saldo dibuka) — tidak ada timer
/// yang membacanya berkala. Beranda tetap memakai saldo dari `GET /api/v1/me`; provider ini
/// dipakai alur isi saldo yang butuh aturan nominalnya.
class WalletState {
  const WalletState({
    this.wallet,
    this.loading = true,
    this.errorMessage,
  });

  /// `null` selama pembacaan pertama belum selesai.
  final CustomerWallet? wallet;
  final bool loading;
  final String? errorMessage;

  int get balance => wallet?.balance ?? 0;

  bool get canTopUp => wallet?.topUpAvailable ?? false;

  WalletState copyWith({
    CustomerWallet? wallet,
    bool? loading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return WalletState(
      wallet: wallet ?? this.wallet,
      loading: loading ?? this.loading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class WalletController extends StateNotifier<WalletState> {
  WalletController(this._repository) : super(const WalletState());

  final WalletRepository _repository;

  /// Membaca ulang saldo + aturan isi saldo.
  Future<void> refresh() async {
    state = state.copyWith(loading: state.wallet == null, clearError: true);

    try {
      final wallet = await _repository.getWallet();
      if (!mounted) return;
      state = WalletState(wallet: wallet, loading: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }
}

final walletProvider = StateNotifierProvider.autoDispose<WalletController, WalletState>((ref) {
  final controller = WalletController(ref.watch(walletRepositoryProvider));
  // Dibaca sekali saat layar isi saldo dibuka; pemanggil yang memicu ulang (`refresh`).
  unawaited(controller.refresh());

  // Saldo bisa bertambah tanpa pengguna menyentuh aplikasinya: notifikasi gateway yang
  // terlambat, atau staf menekan **Sinkronkan** di dashboard. Server mengabarkannya lewat push,
  // dan begitu kabar itu tiba dompet dibaca sekali lagi — reaksi atas satu peristiwa, bukan
  // pembacaan berkala (§5.3).
  final updates = ref.watch(pushNotificationsProvider).walletUpdated.listen((_) {
    unawaited(controller.refresh());
  });
  ref.onDispose(updates.cancel);

  return controller;
});

/// Alur isi saldo satu kali jalan: ajukan nominal → bayar di halaman gateway → periksa hasil.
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
  final CustomerTopUpIntent? intent;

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
    CustomerTopUpIntent? intent,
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

  final WalletRepository _repository;

  /// Mengajukan nominal isi saldo. Mengembalikan `true` kalau halaman pembayarannya siap dibuka.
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

      // Server menolak tagihan kedua; yang benar ditampilkan adalah tagihan yang sudah ada —
      // bukan pesan galat yang menyuruh mengulang hal yang sama. Ini jaring pengaman untuk
      // kalau pemeriksaan saat layar dibuka terlewat (mis. offline sesaat).
      final existing = _pendingIntentFrom(error);
      if (existing != null) {
        state = state.copyWith(
          submitting: false,
          intent: existing,
          clearError: true,
          notice: 'Masih ada isi saldo yang menunggu pembayaran.',
        );
        return false;
      }

      state = state.copyWith(submitting: false, errorMessage: _messageFor(error));
      return false;
    }
  }

  /// Memuat tagihan yang sudah berjalan saat layar dibuka.
  ///
  /// Satu kali per pembukaan layar, bukan berkala: kalau masih ada niat yang menunggu, layarnya
  /// harus menampilkan tagihan itu beserta tombol membukanya lagi — bukan formulir nominal kedua.
  /// Niat yang sudah lunas/kedaluwarsa tidak dianggap berjalan, jadi keadaan yang terakhir
  /// dipakai pengguna tetap apa adanya.
  Future<void> loadActive() async {
    if (state.intent != null) return;

    try {
      final active = await _repository.getActiveTopUp();
      if (!mounted || active == null || state.intent != null) return;

      state = state.copyWith(intent: active);
    } on ApiException {
      // Gagal membaca tagihan yang berjalan tidak menghalangi layar: formulir tetap bisa
      // dipakai, dan server akan menolaknya dengan jelas kalau ternyata masih ada tagihan.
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
        notice: updated.status.isPaid
            ? null
            : 'Pembayaran belum masuk. Coba lagi setelah membayar.',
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
    'PAYMENT_GATEWAY_UNAVAILABLE' => 'Isi saldo sedang tidak tersedia. Coba lagi nanti.',
    'RATE_LIMITED' => 'Terlalu banyak percobaan. Tunggu sebentar.',
    'PAYMENT_GATEWAY_ERROR' => 'Halaman pembayaran gagal dibuat. Coba lagi nanti.',
    // Kredensial ditolak tidak akan berubah kalau diulang; jangan tawarkan "coba lagi".
    'PAYMENT_GATEWAY_AUTH_FAILED' => 'Isi saldo belum bisa diproses. Hubungi admin.',
    _ => error.message,
  };

  /// Niat yang sudah menunggu, ikut dibawa server pada penolakan `TOPUP_ALREADY_PENDING`.
  CustomerTopUpIntent? _pendingIntentFrom(ApiException error) {
    if (error.code != 'TOPUP_ALREADY_PENDING') return null;

    final intent = error.details['intent'];
    return intent is Map
        ? CustomerTopUpIntent.fromJson(Map<String, dynamic>.from(intent))
        : null;
  }
}

final topUpProvider = StateNotifierProvider.autoDispose<TopUpController, TopUpState>((ref) {
  final controller = TopUpController(ref.watch(walletRepositoryProvider));

  // Layar dibuka: tagihan yang masih menunggu dimuat sekali supaya yang tampil adalah tagihan
  // itu, bukan formulir nominal yang akan ditolak server. Pemanggil berikutnya (`submit`,
  // `check`) tetap bereaksi atas tindakan pengguna.
  unawaited(controller.loadActive());

  return controller;
});

/// Ukuran satu halaman riwayat isi saldo.
///
/// Lebih kecil dari halaman order (20) karena tiap barisnya ringkas: nominal, status, dan
/// waktu. Satu layar penuh sudah cukup untuk menjawab "isi saldo saya yang mana yang masuk".
const topUpHistoryPageSize = 20;

/// Riwayat isi saldo penumpang, terbaru dulu.
class TopUpHistoryState {
  const TopUpHistoryState({
    this.items = const [],
    this.loading = true,
    this.loadingOlder = false,
    this.hasMore = false,
    this.cursor,
    this.errorMessage,
  });

  final List<CustomerTopUpIntent> items;
  final bool loading;
  final bool loadingOlder;
  final bool hasMore;
  final String? cursor;
  final String? errorMessage;

  TopUpHistoryState copyWith({
    List<CustomerTopUpIntent>? items,
    bool? loading,
    bool? loadingOlder,
    bool? hasMore,
    String? cursor,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TopUpHistoryState(
      items: items ?? this.items,
      loading: loading ?? this.loading,
      loadingOlder: loadingOlder ?? this.loadingOlder,
      hasMore: hasMore ?? this.hasMore,
      cursor: cursor ?? this.cursor,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class TopUpHistoryController extends StateNotifier<TopUpHistoryState> {
  TopUpHistoryController(this._repository) : super(const TopUpHistoryState());

  final WalletRepository _repository;

  /// Membaca ulang halaman pertama riwayat.
  Future<void> refresh() async {
    state = state.copyWith(loading: state.items.isEmpty, clearError: true);

    try {
      final page = await _repository.listTopUps(limit: topUpHistoryPageSize);
      if (!mounted) return;

      state = TopUpHistoryState(
        items: page.items,
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        loading: false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  /// Halaman riwayat berikutnya (yang lebih lama).
  Future<void> loadOlder() async {
    final cursor = state.cursor;
    if (cursor == null || state.loadingOlder) return;

    state = state.copyWith(loadingOlder: true, clearError: true);

    try {
      final page = await _repository.listTopUps(
        cursor: cursor,
        limit: topUpHistoryPageSize,
      );
      if (!mounted) return;

      state = state.copyWith(
        items: [...state.items, ...page.items],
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

final topUpHistoryProvider =
    StateNotifierProvider.autoDispose<TopUpHistoryController, TopUpHistoryState>((ref) {
      final controller = TopUpHistoryController(ref.watch(walletRepositoryProvider));
      unawaited(controller.refresh());

      // Kabar "saldo bertambah" berarti satu baris riwayat berubah statusnya — dibaca ulang
      // sekali saat peristiwa itu tiba, supaya "Menunggu pembayaran" tidak tertinggal di layar
      // padahal admin sudah menyetujuinya.
      final updates = ref.watch(pushNotificationsProvider).walletUpdated.listen((_) {
        unawaited(controller.refresh());
      });
      ref.onDispose(updates.cancel);

      return controller;
    });

/// Ukuran satu halaman mutasi saldo. Sama dengan riwayat isi saldo: satu layar penuh sudah
/// cukup untuk menjawab "kok saldo saya berubah".
const walletLedgerPageSize = 20;

/// Mutasi saldo penumpang, terbaru dulu.
///
/// Dipisah dari [TopUpHistoryState] karena pertanyaannya berbeda dan sumbernya berbeda pula:
/// tab "Isi saldo" membaca niat top up, tab "Mutasi" membaca ledger dompet. Menggabungkan
/// keduanya dalam satu state akan membuat dua daftar saling menimpa saat dimuat bersamaan.
class WalletLedgerState {
  const WalletLedgerState({
    this.entries = const [],
    this.loading = true,
    this.loadingOlder = false,
    this.hasMore = false,
    this.cursor,
    this.errorMessage,
  });

  final List<CustomerWalletEntry> entries;
  final bool loading;
  final bool loadingOlder;
  final bool hasMore;
  final String? cursor;
  final String? errorMessage;

  WalletLedgerState copyWith({
    List<CustomerWalletEntry>? entries,
    bool? loading,
    bool? loadingOlder,
    bool? hasMore,
    String? cursor,
    String? errorMessage,
    bool clearError = false,
  }) {
    return WalletLedgerState(
      entries: entries ?? this.entries,
      loading: loading ?? this.loading,
      loadingOlder: loadingOlder ?? this.loadingOlder,
      hasMore: hasMore ?? this.hasMore,
      cursor: cursor ?? this.cursor,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class WalletLedgerController extends StateNotifier<WalletLedgerState> {
  WalletLedgerController(this._repository) : super(const WalletLedgerState());

  final WalletRepository _repository;

  /// Membaca ulang halaman pertama mutasi.
  Future<void> refresh() async {
    state = state.copyWith(loading: state.entries.isEmpty, clearError: true);

    try {
      final page = await _repository.listLedger(limit: walletLedgerPageSize);
      if (!mounted) return;

      state = WalletLedgerState(
        entries: page.items,
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        loading: false,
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
      final page = await _repository.listLedger(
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

final walletLedgerProvider =
    StateNotifierProvider.autoDispose<WalletLedgerController, WalletLedgerState>((ref) {
      final controller = WalletLedgerController(ref.watch(walletRepositoryProvider));
      unawaited(controller.refresh());

      // Kabar "saldo bertambah" berarti satu baris mutasi baru — dibaca ulang sekali saat
      // peristiwa itu tiba, supaya angka di layar tidak tertinggal dari yang tercatat.
      final updates = ref.watch(pushNotificationsProvider).walletUpdated.listen((_) {
        unawaited(controller.refresh());
      });
      ref.onDispose(updates.cancel);

      return controller;
    });
