import 'package:connect_driver/app/router/app_router.dart';
import 'package:connect_driver/core/notifications/push_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pengujian bagian notifikasi yang **murni** — tanpa Firebase, tanpa platform channel.
///
/// Yang diuji di sini adalah kontrak antar-lapisan, bukan perilaku plugin: id kanal harus sama
/// dengan yang dikirim server, dan hanya payload tawaran yang boleh membuka beranda. Keduanya
/// mudah rusak tanpa terlihat — notifikasi yang menunjuk kanal tak dikenal dibuang Android
/// tanpa galat apa pun.
void main() {
  test('id kanal notifikasi sama dengan yang dikirim server', () {
    // Server menaruh id ini di `android.notification.channel_id`
    // (lihat `DRIVER_OFFER_CHANNEL_ID` di `admin_api/src/server/push.service.ts`).
    expect(driverOfferChannelId, 'connect_orders');
  });

  test('payload tawaran membuka beranda', () {
    expect(
      offerTapTargetFor({'type': 'order.available', 'order_id': 'ord_1'}),
      AppRoutes.home,
    );
  });

  test('payload lain tidak memicu navigasi', () {
    expect(offerTapTargetFor({'type': 'order.removed'}), isNull);
    expect(offerTapTargetFor(const {}), isNull);
  });
}
