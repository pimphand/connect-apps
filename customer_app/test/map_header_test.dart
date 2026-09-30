// Header layar peta: tombol kembali tidak boleh menimpa judul, dan tidak ada lagi label
// koneksi realtime.
//
// Regresi yang dijaga: tiap layar peta dulu menyusun bar-nya sendiri lalu menaruh tombol
// kembali sebagai lapisan mengambang di atas bar itu — tombolnya menutupi judul di
// belakangnya. Di [MapHeader] tombol kembali adalah bagian dari baris yang sama; test ini
// mengunci tata letak itu supaya tidak ada layar berikutnya yang mengulang kesalahannya.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/widgets/map_header.dart';

Future<void> _pumpHeader(
  WidgetTester tester, {
  VoidCallback? onBack,
  Widget? leading,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MapHeader(
          title: 'Menuju titik jemput',
          subtitle: 'ORD-2026-0001',
          leading: leading,
          onBack: onBack,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('judul, subjudul, dan tombol kembali ada di satu baris', (tester) async {
    var backPressed = 0;

    await _pumpHeader(tester, onBack: () => backPressed++);

    expect(find.text('Menuju titik jemput'), findsOneWidget);
    expect(find.text('ORD-2026-0001'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    expect(backPressed, 1);
  });

  testWidgets('tombol kembali tidak menimpa judul', (tester) async {
    await _pumpHeader(tester, onBack: () {});

    final back = tester.getRect(find.byIcon(Icons.arrow_back));
    final title = tester.getRect(find.text('Menuju titik jemput'));

    expect(
      back.overlaps(title),
      isFalse,
      reason: 'tombol kembali pernah duduk di atas judul sebagai lapisan mengambang',
    );
  });

  testWidgets('tidak ada label koneksi realtime di header', (tester) async {
    await _pumpHeader(tester, onBack: () {}, leading: const Icon(Icons.my_location));

    expect(find.text('Realtime'), findsNothing);
    expect(find.byIcon(Icons.bolt), findsNothing);
  });
}
