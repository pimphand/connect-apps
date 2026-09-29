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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/api_client.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/core/realtime/ws_realtime_service.dart';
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
}
