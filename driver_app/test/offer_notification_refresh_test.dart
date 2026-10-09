// Ketukan notifikasi tawaran harus menyegarkan snapshot daftar di beranda.
//
// Yang diuji di sini jembatan antar dua lapisan: `PushNotifications.openFromNotification`
// mengumumkan `orderTapped`, dan `offersProvider` meresponsnya dengan `refresh()`. Tanpa
// jembatan ini, ketukan hanya membuka beranda — daftar bisa tetap memuat isi lama (mis. kartu
// yang hilang karena jendela tawaran lewat), persis gejala "notifikasi diketuk tapi ordernya
// tidak ada di daftar tawaran".

import 'package:connect_driver/app/router/app_router.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/notifications/push_notifications.dart';
import 'package:connect_driver/core/realtime/realtime_service.dart';
import 'package:connect_driver/core/realtime/ws_realtime_service.dart';
import 'package:connect_driver/core/repositories/driver_repository.dart';
import 'package:connect_driver/features/offers/data/offers_data.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Repository tiruan yang hanya menghitung pemanggilan snapshot (`availableOrders`);
/// sisanya sengaja melempar supaya uji gagal keras bila jalur lain ikut terpicu.
class _FakeOffersRepository implements DriverRepository {
  int availableCalls = 0;

  @override
  Future<List<DriverOffer>> availableOrders({double? lat, double? lng, int limit = 20}) async {
    availableCalls++;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} tidak dipakai di uji ini');
}

/// Kanal feed tiruan yang tidak pernah mengeluarkan event — snapshot diambil oleh
/// `OffersController.start()`, bukan oleh koneksi, supaya jumlah pemanggilan deterministik.
class _IdleRealtime implements RealtimeService {
  @override
  Stream<OrderChannelEvent> get events => const Stream.empty();

  @override
  Stream<DriverFeedEvent> get offerEvents => const Stream.empty();

  @override
  Stream<RealtimeConnectionState> get connectionState => const Stream.empty();

  @override
  RealtimeConnectionState get state => RealtimeConnectionState.idle;

  @override
  Future<void> subscribeToOrder(String orderId) async {}

  @override
  Future<void> subscribeToDriverOffers() async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  test('ketukan notifikasi tawaran memicu penyegaran snapshot daftar', () async {
    final repository = _FakeOffersRepository();
    final push = PushNotifications(FlutterLocalNotificationsPlugin());

    final container = ProviderContainer(
      overrides: [
        driverRepositoryProvider.overrideWithValue(repository),
        driverOffersRealtimeProvider.overrideWithValue(_IdleRealtime()),
        pushNotificationsProvider.overrideWithValue(push),
      ],
    );
    addTearDown(container.dispose);

    // Provider beranda mulai dengan satu snapshot. `listen` menahannya tetap hidup —
    // di aplikasi nyata, `HomeScreen`-lah yang memantaunya lewat `ref.watch`.
    container.listen(offersProvider(true), (_, _) {});
    container.read(offersProvider(true).notifier);
    await pumpEventQueue();
    expect(repository.availableCalls, 1);

    // Ketukan notifikasi order → beranda dibuka + daftar ditanyakan ulang ke server.
    push.openFromNotification(const {'type': 'order.available', 'order_id': 'ord_1'});
    await pumpEventQueue();
    expect(repository.availableCalls, 2);

    // Notifikasi non-tawaran tidak memicu refresh daftar (dompet misalnya, jalurnya sendiri).
    push.openFromNotification(const {'type': 'wallet.topup_credited', 'balance': '45000'});
    await pumpEventQueue();
    expect(repository.availableCalls, 2);
  });

  test('rute ketukan notifikasi tawaran tetap beranda', () {
    expect(
      pushTapTargetFor(const {'type': 'order.available', 'order_id': 'ord_1'}),
      AppRoutes.home,
    );
  });
}
