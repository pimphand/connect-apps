// Kabar saldo dari server dipakai untuk menyegarkan dompet tanpa pembacaan berkala. Yang diuji:
// pemetaan tipe payload ke tujuan navigasi, dan bahwa kabar itu benar-benar memberi sinyal ke
// lapisan dompet/riwayat.

import 'package:connect/app/router/app_router.dart';
import 'package:connect/core/notifications/push_notifications.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pushTapTargetFor memetakan kabar saldo ke riwayat isi saldo', () {
    expect(pushTapTargetFor(const {'type': 'wallet.topup_credited'}), AppRoutes.topUpHistory);
  });

  test('tipe payload yang tidak dikenal tidak punya tujuan', () {
    expect(pushTapTargetFor(const {'type': 'entah'}), isNull);
    expect(pushTapTargetFor(const {}), isNull);
  });

  test('membuka notifikasi saldo memberi sinyal dompet', () async {
    final push = PushNotifications(FlutterLocalNotificationsPlugin());
    final events = <void>[];
    final subscription = push.walletUpdated.listen(events.add);

    // Jalur yang sama dengan ketukan notifikasi di latar belakang / aplikasi dibuka dari mati.
    push.openFromNotification(const {'type': 'wallet.topup_credited'});
    await Future<void>.delayed(Duration.zero);

    expect(events, hasLength(1));

    await subscription.cancel();
    await push.dispose();
  });
}
