// Layar "Tentang aplikasi" menggambar logo dari `assets/images/logo.png`.
//
// Aset yang tidak terdaftar **tidak** menggagalkan kompilasi: `Image.asset` baru mengeluh
// ("Unable to load asset") saat layarnya dibuka di perangkat. Uji ini membukanya di depan
// supaya kesalahan yang sama tidak terulang.

import 'package:connect/features/profile/presentation/about_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('memuat logo brand tanpa error aset', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AboutScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });
}
