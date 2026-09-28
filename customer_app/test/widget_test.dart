// Smoke test dasar untuk aplikasi Connect.
//
// Memastikan app bisa dibangun dan Home screen merender brand + layanan utama.
// Untuk flow yang lebih dalam (booking, order, realtime), tambahkan test
// terpisah dengan override provider di `bookingRepositoryProvider`.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/app/app.dart';

void main() {
  testWidgets('Home screen menampilkan brand Connect', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ConnectApp()));
    await tester.pumpAndSettle();

    // Brand banner dan bottom navigation.
    expect(find.text('CONNECT'), findsOneWidget);
    expect(find.text('Beranda'), findsOneWidget);

    // Layanan utama dan grid layanan.
    expect(find.text('Ojek'), findsOneWidget);
    expect(find.text('Motor, 1 orang'), findsOneWidget);
  });
}
