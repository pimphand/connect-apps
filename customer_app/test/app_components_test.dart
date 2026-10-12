// Komponen redesain R2 — docs/customer_app_redesign.md §5.2.
//
// Yang dikunci:
// 1. `AppButton` mengecil ke 0,98 saat ditekan dan kembali saat dilepas (umpan balik
//    halus, durasi `AppDuration.instant`);
// 2. `OrderStatusBadge` memakai `AnimatedSwitcher` — label status berganti melalui
//    crossfade, bukan tempes mengganti teks;
// 3. `AppSkeleton` menggambar placeholder + kilauan `ShaderMask` (tanpa paket baru);
// 4. `AppCard` yang bisa ditap & `PressScale` memakai umpan balik tekan bersama
//    0,98 — satu implementasi untuk semua tombol/kartu (juga `AppButton`, tile beranda).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/theme/app_theme.dart';
import 'package:connect/core/widgets/app_button.dart';
import 'package:connect/core/widgets/app_card.dart';
import 'package:connect/core/widgets/app_skeleton.dart';
import 'package:connect/core/widgets/order_status_badge.dart';
import 'package:connect/core/widgets/press_scale.dart';
import 'package:connect/core/models/models.dart';

void main() {
  testWidgets('AppButton mengecil halus saat ditekan dan kembali saat dilepas', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AppButton(label: 'Masuk', onPressed: _noop)),
      ),
    );

    final gesture = await tester.startGesture(tester.getCenter(find.byType(AppButton)));
    await tester.pump();

    var scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.scale, 0.98, reason: 'saat ditekan tombol mengecil ke 0,98');
    expect(scale.duration, AppDuration.instant);

    await gesture.up();
    await tester.pumpAndSettle();

    scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.scale, 1, reason: 'setelah dilepas tombol kembali utuh');
  });

  testWidgets('tombol yang dinonaktifkan tidak merespons tekan', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppButton(label: 'Masuk', onPressed: null))),
    );

    final gesture = await tester.startGesture(tester.getCenter(find.byType(AppButton)));
    await tester.pump();

    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('OrderStatusBadge berganti label melalui crossfade, bukan tempes', (tester) async {
    Widget host(OrderStatus status) =>
        MaterialApp(home: Scaffold(body: OrderStatusBadge(status: status)));

    await tester.pumpWidget(host(OrderStatus.pending));

    expect(find.text('Menunggu'), findsOneWidget);
    expect(find.byType(AnimatedSwitcher), findsOneWidget);

    // Ganti status: warna meluruh dan label bersilang ganti, bukan tempes.
    await tester.pumpWidget(host(OrderStatus.completed));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(AnimatedSwitcher), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Selesai'), findsOneWidget);
    expect(find.text('Menunggu'), findsNothing);
  });

  testWidgets('AppSkeleton menggambar placeholder dengan kilauan ShaderMask', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Column(children: [AppSkeleton(height: 20)])),
      ),
    );

    expect(find.byType(ShaderMask), findsOneWidget, reason: 'kilauan shimmer aktif');
    // Abu dasar tetap ada di belakang kilauan.
    expect(
      find.descendant(
        of: find.byType(ShaderMask),
        matching: find.byType(Container),
      ),
      findsWidgets,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('AppCard yang bisa ditap mengecil halus saat ditekan', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppCard(onTap: _noop, child: const Text('Kartu')),
        ),
      ),
    );

    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(AppCard)));
    await tester.pump();

    final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.scale, 0.98, reason: 'kartu yang bisa ditap ikut mengecil');
    expect(scale.duration, AppDuration.instant);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });

  testWidgets('PressScale nonaktif tidak mengubah skala saat ditekan', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PressScale(enabled: false, child: Text('Diam')),
        ),
      ),
    );

    final gesture = await tester.startGesture(tester.getCenter(find.byType(Text)));
    await tester.pump();

    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);

    await gesture.up();
    await tester.pumpAndSettle();
  });
}

void _noop() {}
