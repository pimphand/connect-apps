// Chat penumpang ↔ driver (`docs/chat_api.md`).
//
// Yang dikunci di sini adalah aturan yang mahal kalau salah:
// 1. parser kanal mengenali `chat.message`/`chat.read` dan **mengabaikan** payload yang
//    tidak dikenali, bukan menjatuhkan socket;
// 2. pesan yang sama tidak pernah muncul dua kali (pengirim menerimanya sebagai respons
//    `POST` **dan** sebagai event kanal);
// 3. setelah kanal tersambung ulang klien memakai `?after=<id terakhir>` — bukan meminta
//    ulang seluruh riwayat, dan bukan dengan timer;
// 4. satu socket dipakai bersama layar pelacakan dan layar chat;
// 5. kotak pesan hilang saat belum ada driver atau perjalanan sudah selesai, tetapi
//    riwayatnya tetap terbaca.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/media/chat_image.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/core/realtime/ws_realtime_service.dart';
import 'package:connect/core/widgets/app_button.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/chat/data/chat_data.dart';
import 'package:connect/features/chat/presentation/chat_screen.dart';
import 'package:connect/features/order/data/order_tracking_data.dart';

/* ------------------------------- perkakas uji ------------------------------- */

/// Kanal tiruan tanpa timer: cukup untuk memicu event dan mencatat penyambungan.
class _FakeRealtime implements RealtimeService {
  final _events = StreamController<OrderChannelEvent>.broadcast();
  final _connection = StreamController<RealtimeConnectionState>.broadcast();

  RealtimeConnectionState _state = RealtimeConnectionState.idle;

  int subscribed = 0;
  bool disposed = false;

  @override
  Stream<OrderChannelEvent> get events => _events.stream;

  @override
  Stream<RealtimeConnectionState> get connectionState => _connection.stream;

  @override
  RealtimeConnectionState get state => _state;

  @override
  Future<void> subscribeToOrder(String orderId) async => subscribed++;

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {
    disposed = true;
    await _events.close();
    await _connection.close();
  }

  void emit(OrderChannelEvent event) => _events.add(event);

  void connect() {
    _state = RealtimeConnectionState.connected;
    _connection.add(_state);
  }
}

class _ChatRepository extends MockBookingRepository {
  _ChatRepository({required this.order, this.stored = const []});

  ApiOrder order;
  List<ApiChatMessage> stored;

  /// Panggilan `getOrderMessages` — dipakai untuk memastikan `after` dikirim saat reconnack.
  final calls = <({int limit, String? after, String? cursor})>[];
  final sent = <String>[];

  @override
  Future<ApiOrder> getOrder(String orderId) async => order;

  @override
  Future<ApiPage<ApiChatMessage>> getOrderMessages(
    String orderId, {
    int limit = 50,
    String? after,
    String? cursor,
  }) async {
    calls.add((limit: limit, after: after, cursor: cursor));

    if (after != null) {
      final index = stored.indexWhere((message) => message.id == after);
      return ApiPage<ApiChatMessage>(
        items: index < 0 ? const [] : stored.sublist(index + 1),
        hasMore: false,
        nextCursor: null,
      );
    }

    return ApiPage<ApiChatMessage>(items: stored, hasMore: false, nextCursor: null);
  }

  @override
  Future<ApiChatMessage> sendOrderMessage(String orderId, String body) async {
    sent.add(body);

    final message = ApiChatMessage(
      id: 'sent-${sent.length}',
      orderId: orderId,
      senderRole: ChatSenderRole.customer,
      senderId: 'customer-1',
      senderName: 'Ayu Lestari',
      body: body,
      createdAt: DateTime.now(),
    );

    stored = [...stored, message];
    return message;
  }

  /// Gambar yang benar-benar sampai ke repository: bukti bahwa kompresi di perangkat yang
  /// dikirim, bukan berkas mentahnya.
  final imageUploads = <({int bytes, String mime, String filename})>[];

  /// Kalau diisi, unggahan menggantung sampai completer-nya ditutup — dipakai untuk
  /// memeriksa keadaan **selama** unggahan berjalan.
  Completer<void>? imageGate;

  @override
  Future<ApiChatMessage> sendOrderImageMessage(
    String orderId, {
    required List<int> bytes,
    required String filename,
    required String contentType,
  }) async {
    await imageGate?.future;

    imageUploads.add((bytes: bytes.length, mime: contentType, filename: filename));

    final message = ApiChatMessage(
      id: 'image-${imageUploads.length}',
      orderId: orderId,
      senderRole: ChatSenderRole.customer,
      senderId: 'customer-1',
      senderName: 'Ayu Lestari',
      body: '',
      image: ApiChatImage(
        url: 'https://cdn.contoh.test/gambar.webp',
        mime: contentType,
        width: 800,
        height: 600,
        bytes: bytes.length,
      ),
      createdAt: DateTime.now(),
    );

    stored = [...stored, message];
    return message;
  }
}

/// PNG 1×1 transparan.
///
/// Dipakai untuk membuktikan gelembung gambar benar-benar menggambar gambar — dan hanya
/// bisa lewat gambar yang sah, karena byte sembarang akan gagal dikodekan dan melempar
/// galat di tengah test.
const _onePixelPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8AAAwAB/AF+7Sd9AAAAAElFTkSuQmCC';

PickedChatImage _pickedImage([int size = 4]) =>
    PickedChatImage(bytes: Uint8List.fromList(List<int>.filled(size, 7)), mimeType: 'image/webp', filename: 'chat.webp');

ApiChatMessage _imageMessage({String url = 'https://cdn.contoh.test/gambar.webp'}) {
  return ApiChatMessage(
    id: 'img-1',
    orderId: 'o-1',
    senderRole: ChatSenderRole.driver,
    senderId: 'driver-1',
    senderName: 'Budi Santoso',
    body: '',
    image: ApiChatImage(url: url, mime: 'image/png', width: 1, height: 1, bytes: 68),
    createdAt: DateTime(2026, 9, 29, 10, 1),
  );
}

ApiChatMessage _message({
  required String id,
  required ChatSenderRole role,
  String body = 'Halo',
  DateTime? createdAt,
  DateTime? readAt,
}) {
  return ApiChatMessage(
    id: id,
    orderId: 'o-1',
    senderRole: role,
    senderId: role == ChatSenderRole.driver ? 'driver-1' : 'customer-1',
    senderName: role == ChatSenderRole.driver ? 'Budi Santoso' : 'Ayu Lestari',
    body: body,
    createdAt: createdAt ?? DateTime(2026, 9, 29, 10, 0),
    readAt: readAt,
  );
}

ApiOrder _order({OrderStatus status = OrderStatus.driverAssigned, bool withDriver = true}) {
  return ApiOrder(
    id: 'o-1',
    code: 'ORD-2026-0001',
    status: status,
    serviceType: 'motor',
    driver: withDriver
        ? const ApiDriverSummary(
            id: 'driver-1',
            name: 'Budi Santoso',
            phone: '081298765401',
            vehicleType: 'motor',
            plateNumber: 'D 1234 ABC',
          )
        : null,
    pickup: const ApiLocation(address: 'RS Agung', lat: -6.9175, lng: 107.6191),
    drop: const ApiLocation(address: 'Gedung Prima', lat: -6.9271, lng: 107.6330),
    total: 18000,
    canCancel: true,
  );
}

/// Klien API tanpa jaringan sama sekali — cukup untuk memeriksa bagaimana URL gambar
/// diselesaikan, karena bagian itu murni dan tidak mengirim request.
ApiClient _clientWithToken(String? token) => ApiClient(
  Dio(),
  tokenStore: TokenStore(
    const FlutterSecureStorage(),
    accessToken: token,
    persist: false,
  ),
);

ProviderContainer _container(BookingRepository repository, RealtimeService realtime) {
  final container = ProviderContainer(
    overrides: [
      bookingRepositoryProvider.overrideWithValue(repository),
      realtimeServiceFactoryProvider.overrideWithValue(() => realtime),
    ],
  );

  // `chatProvider` bersifat `autoDispose`: tanpa penyimak ia dibuang begitu satu pembacaan
  // selesai, sehingga pembacaan berikutnya memulai percakapan dari nol dan keadaan yang
  // sedang diuji (mis. pratinjau saat unggahan berjalan) hilang tanpa jejak.
  container.listen(chatProvider('o-1'), (_, _) {});

  return container;
}

Future<void> _pumpChat(
  WidgetTester tester, {
  required _ChatRepository repository,
  required _FakeRealtime realtime,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bookingRepositoryProvider.overrideWithValue(repository),
        realtimeServiceFactoryProvider.overrideWithValue(() => realtime),
      ],
      child: const MaterialApp(home: ChatScreen(orderId: 'o-1')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('parser kanal chat', () {
    test('chat.message membawa pesan lengkap', () {
      final event =
          parseChannelPayload(
                jsonEncode({
                  'type': 'chat.message',
                  'order_id': 'o-1',
                  'message': {
                    'id': 'm-1',
                    'order_id': 'o-1',
                    'sender_role': 'driver',
                    'sender_id': 'driver-1',
                    'sender_name': 'Budi Santoso',
                    'body': 'Siap, saya berhenti di depan halte',
                    'read_at': null,
                    'created_at': '2026-09-29T10:02:05.000Z',
                  },
                  'at': '2026-09-29T10:02:05.000Z',
                }),
              )!
              as ChannelChatMessageEvent;

      expect(event.message.id, 'm-1');
      expect(event.message.senderRole, ChatSenderRole.driver);
      expect(event.message.senderName, 'Budi Santoso');
      expect(event.message.readAt, isNull);
      expect(event.message.createdAt.isUtc, isTrue);
    });

    test('chat.read membawa pembaca dan pesan terakhir yang dibaca', () {
      final event =
          parseChannelPayload(
                jsonEncode({
                  'type': 'chat.read',
                  'order_id': 'o-1',
                  'reader': 'driver',
                  'last_read_message_id': 'm-1',
                  'read_at': '2026-09-29T10:02:11.000Z',
                  'at': '2026-09-29T10:02:11.000Z',
                }),
              )!
              as ChannelChatReadEvent;

      expect(event.reader, ChatSenderRole.driver);
      expect(event.lastReadMessageId, 'm-1');
      expect(event.readAt, DateTime.utc(2026, 9, 29, 10, 2, 11));
    });

    test('pesan berbentuk baru diabaikan, bukan menjatuhkan socket', () {
      // Payload tanpa `created_at`/`sender_role`: versi server yang lebih baru tidak boleh
      // membuat aplikasi lama crash.
      expect(
        parseChannelPayload(
          jsonEncode({
            'type': 'chat.message',
            'order_id': 'o-1',
            'message': {'id': 'm-1', 'body': 'halo'},
          }),
        ),
        isNull,
      );
    });
  });

  group('mergeChatMessage', () {
    test('pesan yang sama tidak digandakan', () {
      final first = _message(id: 'm-1', role: ChatSenderRole.customer, body: 'Halo');
      final duplicate = _message(
        id: 'm-1',
        role: ChatSenderRole.customer,
        body: 'Halo',
        readAt: DateTime(2026, 9, 29, 10, 5),
      );

      final merged = mergeChatMessage(mergeChatMessage(const [], first), duplicate);

      expect(merged, hasLength(1));
      expect(merged.single.readAt, DateTime(2026, 9, 29, 10, 5));
    });

    test('pesan diurutkan lama → baru walau event datang tidak berurutan', () {
      final later = _message(
        id: 'm-2',
        role: ChatSenderRole.driver,
        createdAt: DateTime(2026, 9, 29, 10, 1),
      );
      final earlier = _message(
        id: 'm-1',
        role: ChatSenderRole.customer,
        createdAt: DateTime(2026, 9, 29, 10, 0),
      );

      final merged = mergeChatMessage(mergeChatMessage(const [], later), earlier);

      expect(merged.map((message) => message.id), ['m-1', 'm-2']);
    });
  });

  group('applyChatReadReceipt', () {
    test('hanya menandai pesan sendiri sampai pesan terakhir yang dibaca', () {
      final messages = [
        _message(id: 'm-1', role: ChatSenderRole.customer),
        _message(
          id: 'm-2',
          role: ChatSenderRole.driver,
          createdAt: DateTime(2026, 9, 29, 10, 1),
        ),
        _message(
          id: 'm-3',
          role: ChatSenderRole.customer,
          createdAt: DateTime(2026, 9, 29, 10, 2),
        ),
      ];

      final updated = applyChatReadReceipt(
        messages,
        reader: ChatSenderRole.driver,
        lastReadMessageId: 'm-1',
        readAt: DateTime(2026, 9, 29, 10, 3),
      );

      expect(updated[0].readAt, DateTime(2026, 9, 29, 10, 3));
      // Pesan driver sendiri tidak ditandai, dan pesan setelah batas juga tidak.
      expect(updated[1].readAt, isNull);
      expect(updated[2].readAt, isNull);
    });

    test('tetap bekerja walau pesan penanda tidak dipegang klien', () {
      final messages = [
        _message(id: 'm-1', role: ChatSenderRole.customer),
        _message(
          id: 'm-2',
          role: ChatSenderRole.customer,
          createdAt: DateTime(2026, 9, 29, 10, 30),
        ),
      ];

      final updated = applyChatReadReceipt(
        messages,
        reader: ChatSenderRole.driver,
        lastReadMessageId: 'hilang',
        readAt: DateTime(2026, 9, 29, 10, 5),
      );

      expect(updated[0].readAt, DateTime(2026, 9, 29, 10, 5));
      // Dikirim setelah waktu baca → belum dibaca.
      expect(updated[1].readAt, isNull);
    });
  });

  group('aturan kapan percakapan boleh ditulisi', () {
    test('butuh driver, dan tertutup setelah perjalanan berakhir', () {
      expect(
        chatHasCounterpart(order: _order(), status: OrderStatus.driverAssigned),
        isTrue,
      );
      expect(
        chatHasCounterpart(order: _order(withDriver: false), status: OrderStatus.pending),
        isFalse,
      );
      // Status setelah `driver_assigned` selalu berarti sudah ada driver, walau DTO order
      // belum membawa datanya (mis. mode mock).
      expect(
        chatHasCounterpart(order: _order(withDriver: false), status: OrderStatus.tripStarted),
        isTrue,
      );
    });

    test('alasan penutupan dibedakan antara belum ada driver dan sudah selesai', () {
      const tanpaDriver = ChatState(status: OrderStatus.searchingDriver);
      expect(tanpaDriver.canSend, isFalse);
      expect(tanpaDriver.closedReason, 'Chat tersedia setelah driver mengambil pesananmu.');

      const selesai = ChatState(status: OrderStatus.completed, order: null);
      expect(selesai.canSend, isFalse);
      expect(selesai.closedReason, contains('perjalanan sudah selesai'));

      const dibatalkan = ChatState(status: OrderStatus.cancelled);
      expect(dibatalkan.closedReason, contains('pesanan dibatalkan'));

      const berjalan = ChatState(status: OrderStatus.driverArriving);
      expect(berjalan.closedReason, isNull);
    });
  });

  group('gambar chat', () {
    test('URL absolut dari server dipakai apa adanya', () {
      final request = resolveChatImage(
        _clientWithToken('token-uji'),
        'https://pub-contoh.r2.dev/chat/a/b.webp',
      );

      expect(request.url, 'https://pub-contoh.r2.dev/chat/a/b.webp');
      // Bucket publik tidak butuh otorisasi, dan mengirim token ke host lain hanya
      // menambah tempat yang bisa membocorkannya.
      expect(request.headers, isNull);
    });

    test('jalur relatif diselesaikan ke API lengkap dengan bearer token', () {
      final request = resolveChatImage(
        _clientWithToken('token-uji'),
        '/api/v1/orders/o-1/messages/m-1/image',
      );

      // Bentuk ini yang dipakai saat dev: objeknya ada di R2 lokal, jadi gambarnya harus
      // diminta lewat API — dan itu butuh token yang sama dengan request lain.
      expect(request.url, startsWith('http'));
      expect(request.url, endsWith('/api/v1/orders/o-1/messages/m-1/image'));
      expect(request.headers?['Authorization'], 'Bearer token-uji');
    });

    test('tanpa token tidak ada header otorisasi', () {
      final request = resolveChatImage(
        _clientWithToken(null),
        '/api/v1/orders/o-1/messages/m-1/image',
      );

      expect(request.url, startsWith('http'));
      expect(request.headers, isNull);
    });

    test('data: URI dibaca sebagai byte, bukan diperlakukan sebagai URL', () {
      final bytes = chatImageInlineBytes('data:image/png;base64,$_onePixelPngBase64');

      expect(bytes, isNotNull);
      expect(bytes, isNotEmpty);
      expect(chatImageInlineBytes('https://cdn.contoh.test/gambar.webp'), isNull);
      expect(chatImageInlineBytes('data:image/png;base64,bukan%%base64'), isNull);
    });

    test('gambar dikirim lewat repository dan menggantikan pratinjau', () async {
      final repository = _ChatRepository(order: _order());
      final container = _container(repository, _FakeRealtime());
      addTearDown(container.dispose);

      final controller = container.read(chatProvider('o-1').notifier);
      await controller.retry();

      expect(await controller.sendImage(_pickedImage(12)), isTrue);

      expect(repository.imageUploads.single.bytes, 12);
      expect(repository.imageUploads.single.mime, 'image/webp');

      final state = container.read(chatProvider('o-1'));
      expect(state.pendingImage, isNull);
      expect(state.messages.last.image, isNotNull);
    });

    test('pratinjau tampil selama unggahan berjalan, lalu dilepas', () async {
      final repository = _ChatRepository(order: _order())..imageGate = Completer<void>();
      final container = _container(repository, _FakeRealtime());
      addTearDown(container.dispose);

      final controller = container.read(chatProvider('o-1').notifier);
      await controller.retry();

      // Sengaja tidak ditunggu: yang diperiksa justru keadaan di tengah unggahan.
      final pending = controller.sendImage(_pickedImage(9));
      await Future<void>.delayed(Duration.zero);

      expect(container.read(chatProvider('o-1')).pendingImage, isNotNull);
      expect(container.read(chatProvider('o-1')).sending, isTrue);

      repository.imageGate!.complete();
      await pending;

      expect(container.read(chatProvider('o-1')).pendingImage, isNull);
      expect(container.read(chatProvider('o-1')).sending, isFalse);
    });

    test('tanpa lawan bicara gambar tidak ikut dikirim', () async {
      final repository = _ChatRepository(
        order: _order(status: OrderStatus.searchingDriver, withDriver: false),
      );
      final container = _container(repository, _FakeRealtime());
      addTearDown(container.dispose);

      final controller = container.read(chatProvider('o-1').notifier);
      await controller.retry();

      expect(await controller.sendImage(_pickedImage()), isFalse);
      expect(repository.imageUploads, isEmpty);
    });

    testWidgets('tombol lampiran menawarkan galeri dan kamera', (tester) async {
      await _pumpChat(
        tester,
        repository: _ChatRepository(order: _order()),
        realtime: _FakeRealtime(),
      );

      await tester.tap(find.byTooltip('Kirim gambar'));
      await tester.pumpAndSettle();

      expect(find.text('Pilih dari galeri'), findsOneWidget);
      expect(find.text('Ambil foto'), findsOneWidget);
    });

    testWidgets('pesan bergambar digambar sebagai gambar, bukan gelembung kosong', (
      tester,
    ) async {
      await _pumpChat(
        tester,
        repository: _ChatRepository(
          order: _order(),
          stored: [_imageMessage(url: 'data:image/png;base64,$_onePixelPngBase64')],
        ),
        realtime: _FakeRealtime(),
      );

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Gambar tidak bisa dimuat'), findsNothing);
    });
  });

  test('satu socket dipakai bersama untuk satu order', () {
    final realtime = _FakeRealtime();
    final container = ProviderContainer(
      overrides: [realtimeServiceFactoryProvider.overrideWithValue(() => realtime)],
    );
    addTearDown(container.dispose);

    // Dua penyimak (layar pelacakan + layar chat) pada order yang sama.
    final tracking = container.listen(orderRealtimeProvider('o-1'), (_, _) {});
    final chat = container.listen(orderRealtimeProvider('o-1'), (_, _) {});

    expect(realtime.subscribed, 1);
    expect(chat.read(), same(tracking.read()));

    tracking.close();
    chat.close();
  });

  group('layar chat', () {
    testWidgets('menampilkan riwayat dan menandai pesan sebagai dibaca', (
      tester,
    ) async {
      final repository = _ChatRepository(
        order: _order(),
        stored: [
          _message(id: 'm-1', role: ChatSenderRole.customer, body: 'Saya di depan halte'),
          _message(
            id: 'm-2',
            role: ChatSenderRole.driver,
            body: 'Siap, saya berhenti di depan halte',
            createdAt: DateTime(2026, 9, 29, 10, 1),
          ),
        ],
      );
      final realtime = _FakeRealtime();

      await _pumpChat(tester, repository: repository, realtime: realtime);

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.limit, chatWindowLimit);
      expect(find.text('Saya di depan halte'), findsOneWidget);
      expect(find.text('Siap, saya berhenti di depan halte'), findsOneWidget);
      // Nama lawan bicara di header dan di gelembungnya.
      expect(find.text('Budi Santoso'), findsNWidgets(2));

      // Belum dibaca sampai lawan bicara membukanya.
      expect(find.byIcon(Icons.done), findsOneWidget);
      expect(find.byIcon(Icons.done_all), findsNothing);

      realtime.emit(
        ChannelChatReadEvent(
          orderId: 'o-1',
          reader: ChatSenderRole.driver,
          lastReadMessageId: 'm-1',
          readAt: DateTime(2026, 9, 29, 10, 2),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.done_all), findsOneWidget);
      // Percakapan masih bisa ditulisi.
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('pesan yang dikirim muncul sekali walau event kanal menyusul', (
      tester,
    ) async {
      final repository = _ChatRepository(order: _order());
      final realtime = _FakeRealtime();

      await _pumpChat(tester, repository: repository, realtime: realtime);

      await tester.enterText(find.byType(TextField), 'Tolong tunggu 2 menit');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(repository.sent, ['Tolong tunggu 2 menit']);
      expect(find.text('Tolong tunggu 2 menit'), findsOneWidget);
      // Kotak pesan dikosongkan setelah terkirim.
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, '');

      // Kanal menyiarkan pesan yang sama kembali (pengirim memang menerimanya) — harus
      // dibuang sebagai duplikat, bukan menambah gelembung kedua.
      realtime.emit(
        ChannelChatMessageEvent(
          orderId: 'o-1',
          message: _message(
            id: 'sent-1',
            role: ChatSenderRole.customer,
            body: 'Tolong tunggu 2 menit',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tolong tunggu 2 menit'), findsOneWidget);
    });

    testWidgets('setelah kanal tersambung ulang hanya meminta selisihnya', (
      tester,
    ) async {
      final repository = _ChatRepository(
        order: _order(),
        stored: [_message(id: 'm-1', role: ChatSenderRole.driver, body: 'Halo')],
      );
      final realtime = _FakeRealtime();

      await _pumpChat(tester, repository: repository, realtime: realtime);
      expect(repository.calls, hasLength(1));

      realtime.connect();
      await tester.pumpAndSettle();

      // Bukan snapshot ulang: yang dikirim adalah id pesan terakhir yang dipegang klien.
      expect(repository.calls, hasLength(2));
      expect(repository.calls.last.after, 'm-1');
      expect(repository.calls.last.cursor, isNull);
    });

    testWidgets('percakapan selesai jadi baca-saja, riwayat tetap tampil', (
      tester,
    ) async {
      final repository = _ChatRepository(
        order: _order(status: OrderStatus.completed),
        stored: [_message(id: 'm-1', role: ChatSenderRole.driver, body: 'Sudah sampai ya')],
      );

      await _pumpChat(tester, repository: repository, realtime: _FakeRealtime());

      expect(find.text('Sudah sampai ya'), findsOneWidget);
      expect(find.textContaining('perjalanan sudah selesai'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('sebelum ada driver kotak pesan disembunyikan', (tester) async {
      final repository = _ChatRepository(
        order: _order(status: OrderStatus.searchingDriver, withDriver: false),
      );

      await _pumpChat(tester, repository: repository, realtime: _FakeRealtime());

      expect(find.text('Chat tersedia setelah driver mengambil pesananmu.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });

  // Aturan `docs/chat_api.md` §4.5: pesan yang datang saat layar chat belum dibuka cukup
  // ditandai belum dibaca; isinya diambil (dan ditandai terbaca di server) saat layar chat
  // benar-benar dibuka. Badge di layar pelacakan berdiri di atas aturan itu.
  group('badge pesan belum dibaca', () {
    ProviderContainer containerFor(RealtimeService realtime) {
      final container = ProviderContainer(
        overrides: [realtimeServiceFactoryProvider.overrideWithValue(() => realtime)],
      );
      addTearDown(container.dispose);
      // `unreadChatProvider` autoDispose: tanpa penyimak ia langsung dibuang lagi.
      container.listen(unreadChatProvider('o-1'), (_, _) {});
      return container;
    }

    test('pesan driver menambah hitungan, pesan sendiri dan duplikat tidak', () async {
      final realtime = _FakeRealtime();
      final container = containerFor(realtime);

      expect(container.read(unreadChatProvider('o-1')), 0);

      final fromDriver = _message(id: 'm-1', role: ChatSenderRole.driver);
      realtime.emit(ChannelChatMessageEvent(orderId: 'o-1', message: fromDriver));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(unreadChatProvider('o-1')), 1);

      // Event yang sama datang lagi (kanal bisa mengulang) — tidak boleh menambah.
      realtime.emit(ChannelChatMessageEvent(orderId: 'o-1', message: fromDriver));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(unreadChatProvider('o-1')), 1);

      // Pesan sendiri: pengirim menerima event miliknya, tetapi itu bukan yang "belum dibaca".
      realtime.emit(
        ChannelChatMessageEvent(
          orderId: 'o-1',
          message: _message(id: 'm-2', role: ChatSenderRole.customer),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(unreadChatProvider('o-1')), 1);
    });

    test('membuka layar chat mereset badge dan menahan hitungan selama terbuka', () async {
      final repository = _ChatRepository(
        order: _order(),
        stored: [_message(id: 'm-1', role: ChatSenderRole.driver)],
      );
      final realtime = _FakeRealtime();
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(repository),
          realtimeServiceFactoryProvider.overrideWithValue(() => realtime),
        ],
      );
      addTearDown(container.dispose);

      // Layar pelacakan menyimak badge; layar chat belum dibuka.
      container.listen(unreadChatProvider('o-1'), (_, _) {});
      realtime.emit(
        ChannelChatMessageEvent(
          orderId: 'o-1',
          message: _message(
            id: 'm-2',
            role: ChatSenderRole.driver,
            createdAt: DateTime(2026, 9, 29, 10, 1),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(unreadChatProvider('o-1')), 1);

      // Membuka layar chat membuat provider-nya hidup → badge direset.
      final chat = container.listen(chatProvider('o-1'), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(container.read(unreadChatProvider('o-1')), 0);

      // Selama layar chat terbuka, pesan baru tidak menambah badge.
      realtime.emit(
        ChannelChatMessageEvent(
          orderId: 'o-1',
          message: _message(
            id: 'm-3',
            role: ChatSenderRole.driver,
            createdAt: DateTime(2026, 9, 29, 10, 2),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(unreadChatProvider('o-1')), 0);

      // Menutup layar chat → pesan berikutnya kembali dihitung.
      chat.close();
      await Future<void>.delayed(Duration.zero);
      realtime.emit(
        ChannelChatMessageEvent(
          orderId: 'o-1',
          message: _message(
            id: 'm-4',
            role: ChatSenderRole.driver,
            createdAt: DateTime(2026, 9, 29, 10, 3),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(unreadChatProvider('o-1')), 1);
    });

    testWidgets('tombol menampilkan badge hanya saat ada pesan belum dibaca', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppButton(label: 'Chat', onPressed: null, badgeCount: 3),
          ),
        ),
      );

      expect(find.text('3'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppButton(label: 'Chat', onPressed: null),
          ),
        ),
      );

      expect(find.text('0'), findsNothing);
    });

    testWidgets('hitungan di atas 99 dipendekkan jadi 99+', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppButton(label: 'Chat', onPressed: null, badgeCount: 120),
          ),
        ),
      );

      expect(find.text('99+'), findsOneWidget);
    });
  });
}
