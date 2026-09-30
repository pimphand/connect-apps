import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../../core/media/chat_image.dart';
import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/repositories/booking_repository.dart';
import '../../order/data/order_tracking_data.dart';

/// Panjang maksimal satu pesan — sama dengan `CHAT_MESSAGE_MAX_LENGTH` di server
/// (`admin_api/src/types/chat.ts`). Divalidasi server juga, jadi angka ini hanya
/// supaya pengguna tidak mengetik sepuluh paragraf lalu ditolak.
const chatMessageMaxLength = 500;

/// Jendela pesan yang diambil saat layar chat dibuka.
///
/// Bukan ukuran halaman daftar biasa: satu layar chat dibuka dan langsung perlu konteks
/// percakapan, jadi lebih besar dari `limit` daftar order (20).
const chatWindowLimit = 50;

/// Batas putaran saat menambal celah setelah kanal tersambung ulang.
///
/// Server membalas `has_more` kalau selisihnya lebih banyak dari `limit`; tanpa batas ini
/// klien bisa berputar tanpa henti kalau jawabannya tidak pernah menyusut.
const _gapFillMaxRounds = 5;

/// Cara memuat berkas gambar satu pesan.
///
/// Ada dua bentuk `url` yang mungkin datang dari server, dan keduanya sengaja diselesaikan di
/// satu tempat: di produksi URL-nya absolut (bucket publik R2 — dimuat langsung oleh
/// `Image.network`), sedangkan saat dev ia berupa jalur relatif `/api/v1/...` karena objeknya
/// baru ada di R2 lokal, sehingga gambar harus diminta lewat API — dan itu butuh bearer token
/// yang sama dengan request lain. Tanpa pemisahan ini, gambar akan tampak rusak hanya di dev.
class ChatImageRequest {
  const ChatImageRequest({required this.url, this.headers});

  final String url;
  final Map<String, String>? headers;
}

ChatImageRequest resolveChatImage(ApiClient client, String url) {
  if (url.startsWith('data:') || url.startsWith('http')) {
    return ChatImageRequest(url: url);
  }

  final token = client.tokenStore.accessToken;

  return ChatImageRequest(
    url: '${AppConfig.apiBaseUrl}$url',
    headers: token == null || token.isEmpty
        ? null
        : {'Authorization': 'Bearer $token'},
  );
}

/// Byte gambar untuk `data:` URI (mode mock), atau `null` untuk URL biasa.
///
/// `Image.network` tidak bisa membaca `data:` URI, jadi mode mock — yang tidak punya server
/// tempat menyimpan berkas — perlu jalur sendiri agar gambarnya tetap tampil.
Uint8List? chatImageInlineBytes(String url) {
  final separator = url.indexOf(',');
  if (!url.startsWith('data:') || separator < 0) return null;

  try {
    return base64Decode(url.substring(separator + 1));
  } on FormatException {
    return null;
  }
}

final chatImageRequestProvider = Provider<ChatImageRequest Function(String)>((ref) {
  final client = ref.watch(apiClientProvider);
  return (url) => resolveChatImage(client, url);
});

/// Apakah percakapan sudah punya lawan bicara?
///
/// Server yang memutuskan sebenarnya (`409 ORDER_DRIVER_NOT_ASSIGNED`); di layar kita
/// memakai petunjuk yang sama dari order supaya kotak pesan tidak muncul sebelum ada yang
/// bisa menjawab. Apa pun setelah `driver_assigned` selalu berarti sudah ada driver —
/// petunjuk ini juga yang membuat mode mock (order belum membawa data driver) tetap bisa
/// memakai layar chat.
bool chatHasCounterpart({required ApiOrder? order, required OrderStatus status}) {
  if (order?.driver != null) return true;

  return switch (status) {
    OrderStatus.driverAssigned ||
    OrderStatus.driverArriving ||
    OrderStatus.driverArrived ||
    OrderStatus.tripStarted => true,
    _ => false,
  };
}

/// Menambahkan/menyegarkan satu pesan tanpa duplikat.
///
/// Pengirim menerima pesannya sendiri **dua kali** — sebagai respons `POST` dan sebagai
/// event `chat.message` dari kanal — jadi penggabungan harus berdasarkan `id`, bukan dengan
/// menambah baris setiap kali event datang (aturan di `docs/chat_api.md`).
List<ApiChatMessage> mergeChatMessage(
  List<ApiChatMessage> current,
  ApiChatMessage incoming,
) {
  final index = current.indexWhere((message) => message.id == incoming.id);

  final next = [...current];
  if (index >= 0) {
    next[index] = incoming;
  } else {
    next.add(incoming);
  }

  next.sort((a, b) {
    final byTime = a.createdAt.compareTo(b.createdAt);
    // `id` dipakai sebagai pemecah seri supaya urutannya stabil (List.sort tidak stabil).
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });

  return List.unmodifiable(next);
}

/// Menandai pesan **lawan bicara** sebagai sudah dibaca sampai `lastReadMessageId`.
///
/// `lastReadMessageId` bisa saja belum ada di daftar yang dipegang klien (pesan itu lewat
/// saat socket putus). Dalam hal itu batasnya memakai `readAt` dari server, sehingga centang
/// tetap berubah alih-alih menggantung.
List<ApiChatMessage> applyChatReadReceipt(
  List<ApiChatMessage> messages, {
  required ChatSenderRole reader,
  required String lastReadMessageId,
  DateTime? readAt,
}) {
  final at = readAt ?? DateTime.now();
  final anchorIndex = messages.indexWhere((message) => message.id == lastReadMessageId);
  final anchorTime = anchorIndex >= 0 ? messages[anchorIndex].createdAt : at;

  return List.unmodifiable([
    for (final message in messages)
      if (message.senderRole != reader &&
          message.readAt == null &&
          !message.createdAt.isAfter(anchorTime))
        message.copyWith(readAt: at)
      else
        message,
  ]);
}

class ChatState {
  const ChatState({
    this.messages = const [],
    this.order,
    this.status = OrderStatus.searchingDriver,
    this.loading = true,
    this.loadingOlder = false,
    this.sending = false,
    this.pendingImage,
    this.hasMoreOlder = false,
    this.olderCursor,
    this.connection = RealtimeConnectionState.idle,
    this.errorMessage,
  });

  /// Percakapan terurut lama → baru (urutan yang sama dengan yang dikirim server).
  final List<ApiChatMessage> messages;

  /// Order percakapan ini; dipakai untuk nama/kendaraan driver di header dan aturan kapan
  /// kotak pesan boleh tampil.
  final ApiOrder? order;
  final OrderStatus status;

  final bool loading;
  final bool loadingOlder;
  final bool sending;

  /// Byte gambar yang **sedang diunggah**, dipakai layar sebagai pratinjau.
  ///
  /// Ada supaya pengguna melihat gambarnya seketika, bukan layar diam selama unggahan
  /// berjalan. Begitu server menjawab, pratinjau ini dilepas dan digantikan pesan aslinya —
  /// termasuk salinannya yang datang lewat kanal realtime.
  final Uint8List? pendingImage;

  final bool hasMoreOlder;
  final String? olderCursor;
  final RealtimeConnectionState connection;
  final String? errorMessage;

  bool get hasCounterpart => chatHasCounterpart(order: order, status: status);

  bool get isFinished =>
      status == OrderStatus.completed || status == OrderStatus.cancelled;

  bool get canSend => hasCounterpart && !isFinished;

  /// Kenapa kotak pesan disembunyikan — satu tempat, bukan disimpulkan ulang di widget.
  /// `null` berarti percakapan masih bisa ditulisi.
  String? get closedReason {
    if (isFinished) {
      return status == OrderStatus.cancelled
          ? 'Percakapan ditutup karena pesanan dibatalkan.'
          : 'Percakapan ditutup karena perjalanan sudah selesai.';
    }

    if (!hasCounterpart) return 'Chat tersedia setelah driver mengambil pesananmu.';

    return null;
  }

  String? get driverName => order?.driver?.name;

  String? get driverPlate => order?.driver?.plateNumber;

  ChatState copyWith({
    List<ApiChatMessage>? messages,
    ApiOrder? order,
    OrderStatus? status,
    bool? loading,
    bool? loadingOlder,
    bool? sending,
    Uint8List? pendingImage,
    bool clearPendingImage = false,
    bool? hasMoreOlder,
    String? olderCursor,
    bool clearOlderCursor = false,
    RealtimeConnectionState? connection,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      order: order ?? this.order,
      status: status ?? this.status,
      loading: loading ?? this.loading,
      loadingOlder: loadingOlder ?? this.loadingOlder,
      sending: sending ?? this.sending,
      pendingImage: clearPendingImage ? null : (pendingImage ?? this.pendingImage),
      hasMoreOlder: hasMoreOlder ?? this.hasMoreOlder,
      olderCursor: clearOlderCursor ? null : (olderCursor ?? this.olderCursor),
      connection: connection ?? this.connection,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Percakapan satu order: snapshot `GET /orders/{id}/messages` + event kanal
/// (`chat.message`, `chat.read`) — sama polanya dengan pelacakan, **tanpa polling**.
///
/// Yang perlu ditekankan: `GET` **menandai terbaca** di server. Karena itu ia hanya dipanggil
/// saat layar chat dibuka (atau saat tombol "Coba lagi" ditekan), lalu penambalan celah setelah
/// kanal tersambung ulang memakai `?after=<id terakhir>` — bukan mengambil ulang seluruh
/// riwayat berkala.
class ChatController extends StateNotifier<ChatState> {
  ChatController(this._repository, this._realtime, this.orderId)
    : super(const ChatState());

  final BookingRepository _repository;
  final RealtimeService _realtime;
  final String orderId;

  StreamSubscription<OrderChannelEvent>? _events;
  StreamSubscription<RealtimeConnectionState>? _connection;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Socket bukan milik layar ini: `orderRealtimeProvider(orderId)` yang membuat dan
    // menyambungkannya, dan layar pelacakan memakai instance yang sama.
    _events = _realtime.events.listen(_onEvent);
    _connection = _realtime.connectionState.listen(_onConnectionChange);

    await retry();
  }

  /// Memuat ulang status order + jendela pesan terbaru.
  Future<void> retry() async {
    state = state.copyWith(loading: state.messages.isEmpty, clearError: true);
    await _loadOrder();
    await _loadMessages();
  }

  Future<void> _loadOrder() async {
    try {
      final order = await _repository.getOrder(orderId);
      if (!mounted) return;
      state = state.copyWith(order: order, status: order.status);
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  Future<void> _loadMessages() async {
    try {
      final page = await _repository.getOrderMessages(orderId, limit: chatWindowLimit);
      if (!mounted) return;

      state = state.copyWith(
        messages: page.items,
        hasMoreOlder: page.hasMore,
        olderCursor: page.nextCursor,
        loading: false,
        clearError: true,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loading: false, errorMessage: error.message);
    }
  }

  /// Menambal pesan yang lewat saat socket putus: kirim id terakhir yang dipegang, terima
  /// hanya selisihnya. Inilah pengganti timer pembaca — sekali per sambungan, bukan berkala.
  Future<void> _fillGap() async {
    var last = state.messages.isEmpty ? null : state.messages.last.id;
    if (last == null) {
      await _loadMessages();
      return;
    }

    try {
      for (var round = 0; round < _gapFillMaxRounds; round++) {
        final page = await _repository.getOrderMessages(orderId, after: last);
        if (!mounted || page.items.isEmpty) return;

        var messages = state.messages;
        for (final message in page.items) {
          messages = mergeChatMessage(messages, message);
        }
        state = state.copyWith(messages: messages);

        if (!page.hasMore) return;
        last = page.items.last.id;
      }
    } on ApiException {
      // Gagal menambal bukan keadaan darurat: kanal tetap membawa pesan berikutnya, dan
      // pengguna masih bisa memuat ulang lewat tombol "Coba lagi".
    }
  }

  /// Menggulir ke riwayat yang lebih lama (halaman sebelum pesan tertua yang dipegang).
  Future<void> loadOlder() async {
    final cursor = state.olderCursor;
    if (cursor == null || state.loadingOlder) return;

    state = state.copyWith(loadingOlder: true, clearError: true);

    try {
      final page = await _repository.getOrderMessages(orderId, cursor: cursor);
      if (!mounted) return;

      state = state.copyWith(
        // Halaman lama datang mendahului pesan yang sudah ada.
        messages: [...page.items, ...state.messages],
        hasMoreOlder: page.hasMore,
        olderCursor: page.nextCursor,
        clearOlderCursor: page.nextCursor == null,
        loadingOlder: false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(loadingOlder: false, errorMessage: error.message);
    }
  }

  /// Mengirim pesan. Mengembalikan `true` kalau server menerimanya.
  Future<bool> send(String body) async {
    final text = body.trim();
    if (text.isEmpty || state.sending || !state.canSend) return false;

    state = state.copyWith(sending: true, clearError: true);

    try {
      final message = await _repository.sendOrderMessage(orderId, text);
      if (!mounted) return false;

      state = state.copyWith(
        messages: mergeChatMessage(state.messages, message),
        sending: false,
      );
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;

      // `CHAT_CLOSED` bisa datang kalau perjalanan selesai di sisi lain sementara layar
      // masih terbuka: sekaligus segarkan status supaya kotak pesannya ikut menutup.
      state = state.copyWith(sending: false, errorMessage: error.message);
      if (error.code == 'CHAT_CLOSED') await _loadOrder();
      return false;
    }
  }

  /// Mengunggah satu gambar dan mengirimnya sebagai pesan.
  ///
  /// Mengembalikan `true` kalau server menerimanya. Aturan boleh-tidaknya mengirim gambar
  /// sama dengan pesan teks (`canSend`), jadi tidak ada keadaan yang hanya berlaku di sini —
  /// yang ditambahkan hanya pratinjau lokal selama unggahan berjalan.
  Future<bool> sendImage(PickedChatImage image) async {
    if (state.sending || !state.canSend) return false;

    state = state.copyWith(sending: true, pendingImage: image.bytes, clearError: true);

    try {
      final message = await _repository.sendOrderImageMessage(
        orderId,
        bytes: image.bytes,
        filename: image.filename,
        contentType: image.mimeType,
      );

      if (!mounted) return false;

      state = state.copyWith(
        messages: mergeChatMessage(state.messages, message),
        sending: false,
        clearPendingImage: true,
      );
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;

      // Pratinjau ikut dilepas supaya tidak terlihat seperti pesan yang benar-benar terkirim;
      // kegagalannya dilaporkan lewat jalur yang sama dengan pesan teks (`errorMessage`).
      state = state.copyWith(
        sending: false,
        clearPendingImage: true,
        errorMessage: error.message,
      );
      if (error.code == 'CHAT_CLOSED') await _loadOrder();
      return false;
    }
  }

  void _onEvent(OrderChannelEvent event) {
    if (!mounted) return;

    switch (event) {
      case ChannelChatMessageEvent(:final message):
        state = state.copyWith(messages: mergeChatMessage(state.messages, message));

      case ChannelChatReadEvent(:final reader, :final lastReadMessageId, :final readAt):
        state = state.copyWith(
          messages: applyChatReadReceipt(
            state.messages,
            reader: reader,
            lastReadMessageId: lastReadMessageId,
            readAt: readAt,
          ),
        );

      case ChannelOrderStatusEvent(:final status):
        state = state.copyWith(status: status);

      // Posisi driver & status yang dibawa leg bukan urusan layar chat; pelacakan yang
      // mengurusnya (socket yang sama, penyimak berbeda).
      case ChannelDriverLocationEvent():
      case ChannelReadyEvent():
      case ChannelPongEvent():
      case ChannelErrorEvent():
        break;
    }
  }

  void _onConnectionChange(RealtimeConnectionState connection) {
    if (!mounted) return;
    state = state.copyWith(connection: connection);

    // Kanal tidak menyimpan riwayat: setiap kali tersambung (termasuk setelah putus),
    // samakan keadaan dengan server — sekali per sambungan, tanpa timer.
    if (connection == RealtimeConnectionState.connected) unawaited(_fillGap());
  }

  @override
  void dispose() {
    _events?.cancel();
    _connection?.cancel();
    // Socket milik `orderRealtimeProvider` (dipakai bersama layar pelacakan).
    super.dispose();
  }
}

/// Berapa pesan **driver** yang belum dibaca penumpang untuk satu order.
///
/// Dasar aturannya ada di `docs/chat_api.md` §4.5: `chat.message` yang datang saat layar
/// chat belum dibuka cukup **ditandai belum dibaca** — isinya baru diambil ketika layar chat
/// benar-benar dibuka, sebab membaca snapshot (`GET /orders/{id}/messages`) sekaligus
/// menandai terbaca di server. Badge di layar pelacakan hidup dari aturan itu:
///
/// * `chat.message` dari **driver** menambah hitungan;
/// * pesan sendiri tidak pernah menambah (pengirim juga menerima event miliknya);
/// * id yang sama tidak dihitung dua kali;
/// * begitu layar chat dibuka, hitungan direset dan tidak bertambah selama layar itu masih
///   terbuka — pesannya sedang dibaca, jadi tidak ada yang "belum dibaca".
class UnreadChatController extends StateNotifier<int> {
  UnreadChatController(this._realtime) : super(0) {
    _events = _realtime.events.listen(_onEvent);
  }

  final RealtimeService _realtime;
  StreamSubscription<OrderChannelEvent>? _events;

  /// Jumlah layar chat yang sedang terbuka untuk order ini (normalnya 0 atau 1).
  int _openScreens = 0;

  /// Id pesan yang sudah pernah dihitung — event bisa datang lebih dari sekali.
  final _seen = <String>{};

  bool get _chatOpen => _openScreens > 0;

  void _onEvent(OrderChannelEvent event) {
    if (event is! ChannelChatMessageEvent) return;

    final message = event.message;
    // Pesan sendiri sudah terlihat saat dikirim; yang perlu badge hanya pesan lawan bicara.
    if (message.senderRole != ChatSenderRole.driver) return;
    if (!_seen.add(message.id)) return;
    if (_chatOpen || !mounted) return;

    state++;
  }

  /// Layar chat dibuka: yang sudah ada dianggap terbaca, dan yang menyusul tidak dihitung.
  void open() {
    _openScreens++;
    markRead();
  }

  /// Layar chat ditutup: pesan berikutnya kembali menambah hitungan.
  void close() {
    if (_openScreens > 0) _openScreens--;
  }

  /// Mengosongkan hitungan tanpa menyentuh daftar pesan — bagian "menandai terbaca" di
  /// server tetap milik `GET /orders/{id}/messages`.
  void markRead() {
    if (mounted && state != 0) state = 0;
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }
}

/// Badge satu order; dibuat sekali dan dipakai bersama layar pelacakan (menampilkan) dan
/// layar chat (mereset lewat siklus hidup [chatProvider]).
final unreadChatProvider = StateNotifierProvider.autoDispose
    .family<UnreadChatController, int, String>(
      (ref, orderId) => UnreadChatController(ref.watch(orderRealtimeProvider(orderId))),
    );

final chatProvider = StateNotifierProvider.autoDispose.family<ChatController, ChatState, String>(
  (ref, orderId) {
    final controller = ChatController(
      ref.watch(bookingRepositoryProvider),
      ref.watch(orderRealtimeProvider(orderId)),
      orderId,
    );

    // Membuka percakapan = pesan lawan bicara ditandai terbaca (server melakukannya saat
    // `GET /orders/{id}/messages`). Badge di layar pelacakan disamakan lewat siklus hidup
    // provider ini: menyala selama layar chat hidup, dan pesan yang masuk selama itu tidak
    // dihitung. `watch(...notifier)` dipakai supaya provider badge ikut hidup — bukan untuk
    // membaca nilainya.
    final unread = ref.watch(unreadChatProvider(orderId).notifier);
    var chatClosed = false;
    ref.onDispose(() {
      chatClosed = true;
      unread.close();
    });

    // Mereset badge menyentuh state provider lain, dan itu tidak boleh dilakukan sementara
    // provider ini masih dibangun (`open()` di sini akan melempar). Dijadwalkan setelah build
    // selesai; kalau layar chat keburu ditutup, `chatClosed` mencegah hitungan menggantung.
    scheduleMicrotask(() {
      if (!chatClosed) unread.open();
    });

    unawaited(controller.start());
    return controller;
  },
);
