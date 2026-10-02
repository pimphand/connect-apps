import 'package:connect_driver/app/router/app_router.dart';
import 'package:connect_driver/core/notifications/push_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pengujian bagian notifikasi yang **murni** — tanpa Firebase, tanpa platform channel.
///
/// Yang diuji di sini adalah kontrak antar-lapisan, bukan perilaku plugin: id kanal harus sama
/// dengan yang dikirim server, dan hanya payload yang dikenal yang boleh membuka layar.
/// Keduanya mudah rusak tanpa terlihat — notifikasi yang menunjuk kanal tak dikenal dibuang
/// Android tanpa galat apa pun.
void main() {
  test('ikon kecil notifikasi menunjuk drawable siluet logo brand', () {
    // Nama resource ini dipakai dua tempat: di sini (notifikasi lokal & inisialisasi plugin)
    // dan sebagai `com.google.firebase.messaging.default_notification_icon` di
    // `AndroidManifest.xml` (notifikasi yang digambar FCM). Salah ketik tidak menghasilkan
    // galat — Android diam-diam jatuh ke ikon launcher — jadi namanya dikunci di uji ini.
    expect(androidNotificationIcon, '@drawable/ic_notification');
  });

  test('id kanal notifikasi sama dengan yang dikirim server', () {
    // Server menaruh id ini di `android.notification.channel_id`
    // (lihat `DRIVER_OFFER_CHANNEL_ID` / `DRIVER_WALLET_CHANNEL_ID` di
    // `admin_api/src/server/push.service.ts`).
    expect(driverOfferChannelId, 'connect_orders');
    expect(driverWalletChannelId, 'connect_wallet');
  });

  test('payload tawaran membuka beranda', () {
    expect(
      pushTapTargetFor({'type': 'order.available', 'order_id': 'ord_1'}),
      AppRoutes.home,
    );
  });

  test('payload saldo bertambah membuka dompet', () {
    expect(
      pushTapTargetFor({'type': 'wallet.topup_credited', 'balance': '45000'}),
      AppRoutes.wallet,
    );
  });

  test('payload notifikasi percobaan dari dashboard membuka beranda', () {
    expect(
      pushTapTargetFor({'type': 'diagnostic.push_test', 'driver_id': 'drv_1'}),
      AppRoutes.home,
    );
  });

  test('payload lain tidak memicu navigasi', () {
    expect(pushTapTargetFor({'type': 'order.removed'}), isNull);
    expect(pushTapTargetFor(const {}), isNull);
  });
}
