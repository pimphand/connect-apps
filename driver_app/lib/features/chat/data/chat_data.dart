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
import '../../../core/realtime/ws_realtime_service.dart';
import '../../../core/repositories/driver_repository.dart';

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

/// Peran pengguna aplikasi ini. Layar chat memakainya untuk memisahkan "pesan saya"
/// (gelembung kanan) dari pesan lawan bicara, dan badge belum dibaca menghitung peran lawan.
const _myRole = ChatSenderRole.driver;
const _counterpartRole = ChatSenderRole.customer;

/// Cara memuat berkas gambar satu pesan.
///
/// Ada dua bentuk `url` yang mungkin datang dari server, dan keduanya sengaja diselesaikan di
/// satu tempat: di produksi URL-nya absolut (bucket publik R2 — dimuat langsung oleh
/// `Image.network`), sedangkan saat dev ia berupa jalur relatif `/api/v1/...` karena objeknya
/// baru ada di R2 lokal, sehingga gambar harus diminta lewat API — dan itu butuh bearer token
/// yang sama dengan request lain. Tanpa pemisahan ini, gambar akan tampak rusak hanya di dev.
class ChatImageRequest {
  const ChatImageRequest({
    required this.url,
    this.headers,
    this.fallbackUrl,
    this.fallbackHeaders,
  });

  final String url;
  final Map<String, String>? headers;

  /// Jalur kedua yang dipakai kalau [url] gagal, atau `null` kalau tidak ada yang lebih baik.
  ///
  /// URL publik menunjuk keluar Worker, jadi ia bisa saja tidak bisa dibuka dari perangkat
  /// tertentu (host publik belum aktif, diblokir jaringan, atau objeknya sudah tidak ada).
  /// Endpoint gambar Worker menyajikan **objek yang sama** setelah hak akses diperiksa,
  /// sehingga gambar tidak berhenti sebagai kotak "gagal dimuat".
  final String? fallbackUrl;
  final Map<String, String>? fallbackHeaders;
}

/// Menyelesaikan cara memuat gambar satu pesan.
///
/// [orderId] dan [messageId] hanya dipakai untuk menyiapkan jalur cadangan; keduanya boleh
/// kosong, dan kalau begitu gambar cukup punya satu cara untuk dimuat.
ChatImageRequest resolveChatImage(
  ApiClient client,
  String url, {
  String? orderId,
  String? messageId,
}) {
  if (url.startsWith('data:')) return ChatImageRequest(url: url);

  final token = client.tokenStore.accessToken;
  final auth = token == null || token.isEmpty
      ? null
      : {'Authorization': 'Bearer $token'};

  if (url.startsWith('http')) {
    // URL absolut (bucket publik) dimuat apa adanya — **tanpa** bearer token, karena token itu
    // tidak ada urusannya dengan CDN. Tapi kalau gagal, jalur cadangannya endpoint Worker yang
    // memang meminta Authorization.
    return ChatImageRequest(
      url: url,
      fallbackUrl: _chatImageFallbackUrl(orderId: orderId, messageId: messageId),
      fallbackHeaders: auth,
    );
  }

  // Jalur relatif = objeknya baru ada di R2 lokal dev, jadi wajib lewat API dan butuh token.
  return ChatImageRequest(url: '${AppConfig.apiBaseUrl}$url', headers: auth);
}

/// Endpoint Worker yang menyajikan isi berkas satu pesan gambar.
///
/// Butuh **keduanya** (order dan id pesan), jadi `null` kalau salah satunya tidak diketahui.
String? _chatImageFallbackUrl({String? orderId, String? messageId}) {
  if (orderId == null || messageId == null) return null;

  return '${AppConfig.apiBaseUrl}/api/v1/orders/$orderId/messages/$messageId/image';
}

/// Byte gambar untuk `data:` URI (mode mock), atau `null` untuk URL biasa.
Uint8List? chatImageInlineBytes(String url) {
  final separator = url.indexOf(',');
  if (!url.startsWith('data:') || separator < 0) return null;

  try {
    return base64Decode(url.substring(separator + 1));
  } on FormatException {
    return null;
  }
}

/// Menyelesaikan cara memuat gambar satu pesan.
///
/// Butuh **pesan utuh**, bukan URL-nya saja, karena jalur cadangannya dibentuk dari
/// `order_id` dan id pesannya. Pesan tanpa gambar menghasilkan URL kosong; pemanggil hanya
/// memakainya untuk pesan bergambar.
final chatImageRequestProvider = Provider<ChatImageRequest Function(ApiChatMessage)>((ref) {
  final client = ref.watch(apiClientProvider);

  return (message) => resolveChatImage(
    client,
    message.image?.url ?? '',
    orderId: message.orderId,
    messageId: message.id,
  );
});

/// Apakah percakapan sudah punya lawan bicara?
///
/// Untuk aplikasi driver jawabannya hampir selalu "ya" — order yang tampil di sini memang
/// sudah ditugaskan kepadanya. Yang tersisa hanyalah dua keadaan sementara: order belum
/// selesai dibaca (`order == null`), dan order yang statusnya masih pra-penugasan (bisa
/// terjadi pada riwayat lama). Server tetap penentu akhirnya
/// (`409 ORDER_DRIVER_NOT_ASSIGNED`); petunjuk ini hanya mencegah kotak pesan muncul untuk
/// percakapan yang belum mungkin ada.
bool chatHasCounterpart({required ApiOrder? order, required OrderStatus status}) {
  if (order?.customer != null) return true;

  return switch (status) {
    OrderStatus.driverAssigned ||
    OrderStatus.driverArriving ||
    OrderStatus.driverArrived ||
    OrderStatus.tripStarted ||
    OrderStatus.completed => true,
    OrderStatus.pending || OrderStatus.searchingDriver || OrderStatus.cancelled => false,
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
    this.status = OrderStatus.driverAssigned,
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

  /// Order percakapan ini; dipakai untuk nama penumpang di header dan aturan kapan kotak
  /// pesan boleh tampil.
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
          ? 'Percakapan ditutup karena order dibatalkan.'
          : 'Percakapan ditutup karena perjalanan sudah selesai.';
    }

    if (!hasCounterpart) return 'Chat tersedia setelah order ditugaskan ke kamu.';

    return null;
  }

  String? get customerName => order?.customer?.name;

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
/// (`chat.message`, `chat.read`) — sama polanya dengan order aktif, **tanpa polling**.
///
/// Yang perlu ditekankan: `GET` **menandai terbaca** di server (pesan penumpang dibaca oleh
/// driver). Karena itu ia hanya dipanggil saat layar chat dibuka (atau saat tombol "Coba
/// lagi" ditekan), lalu penambalan celah setelah kanal tersambung ulang memakai
/// `?after=<id terakhir>` — bukan mengambil ulang seluruh riwayat berkala.
class ChatController extends StateNotifier<ChatState> {
  ChatController(this._repository, this._realtime, this.orderId)
    : super(const ChatState());

  final DriverRepository _repository;
  final RealtimeService _realtime;
  final String orderId;

  StreamSubscription<OrderChannelEvent>? _events;
  StreamSubscription<RealtimeConnectionState>? _connection;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Socket bukan milik layar ini: `orderRealtimeProvider(orderId)` yang membuat dan
    // menyambungkannya, dan layar order aktif memakai instance yang sama.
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

  /// Mengunggah satu gambar dan mengirimnya sebagai pesan (bukti antar di titik jemput).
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

      // Pratinjau ikut dilepas supaya tidak terlihat seperti pesan yang benar-benar terkirim.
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

      // Posisi motor & status yang dibawa leg bukan urusan layar chat; layar order aktif
      // yang mengurusnya (socket yang sama, penyimak berbeda).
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
    // Socket milik `orderRealtimeProvider` (dipakai bersama layar order aktif).
    super.dispose();
  }
}

/// Berapa pesan **penumpang** yang belum dibaca driver untuk satu order.
///
/// Dasar aturannya ada di `docs/chat_api.md` §4.5: `chat.message` yang datang saat layar
/// chat belum dibuka cukup **ditandai belum dibaca** — isinya baru diambil ketika layar chat
/// benar-benar dibuka, sebab membaca snapshot (`GET /orders/{id}/messages`) sekaligus
/// menandai terbaca di server. Badge di layar order aktif hidup dari aturan itu:
///
/// * `chat.message` dari **penumpang** menambah hitungan;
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
    // Pesan sendiri sudah terlihat saat dikirim; yang perlu badge hanya pesan penumpang.
    if (message.senderRole != _counterpartRole) return;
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

/// Badge satu order; dibuat sekali dan dipakai bersama layar order aktif (menampilkan) dan
/// layar chat (mereset lewat siklus hidup [chatProvider]).
final unreadChatProvider = StateNotifierProvider.autoDispose
    .family<UnreadChatController, int, String>(
      (ref, orderId) => UnreadChatController(ref.watch(orderRealtimeProvider(orderId))),
    );

final chatProvider = StateNotifierProvider.autoDispose.family<ChatController, ChatState, String>(
  (ref, orderId) {
    final controller = ChatController(
      ref.watch(driverRepositoryProvider),
      ref.watch(orderRealtimeProvider(orderId)),
      orderId,
    );

    // Membuka percakapan = pesan lawan bicara ditandai terbaca (server melakukannya saat
    // `GET /orders/{id}/messages`). Badge di layar order aktif disamakan lewat siklus hidup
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

/// Peran pengguna aplikasi driver — dipakai layar untuk memisahkan pesan sendiri dari
/// pesan penumpang.
ChatSenderRole get chatMyRole => _myRole;
