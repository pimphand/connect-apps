// Penilaian penumpang: bintang 1–5 dikirim ke `POST /api/v1/orders/{id}/rating`, lalu kartu
// berubah menjadi baca-saja.
//
// Yang dikunci di sini:
// 1. bintang interaktif benar-benar memilih nilai yang ditekan (bukan bintang bawaan);
// 2. penilaian hanya bisa dikirim setelah ada minimal satu bintang;
// 3. setelah terkirim, kartu tidak bisa diisi ulang (baca-saja + ucapan terima kasih);
// 4. `ORDER_ALREADY_RATED` diperlakukan sebagai keadaan "sudah dinilai", bukan galat.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/network/api_exception.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/rating/presentation/rating_card.dart';
import 'package:connect/features/rating/presentation/rating_stars.dart';

class _RatingRepository extends MockBookingRepository {
  _RatingRepository({this.error});

  final ApiException? error;
  int? submittedStars;
  String? submittedComment;

  @override
  Future<ApiOrderRating> rateOrder({
    required String orderId,
    required int stars,
    String? comment,
  }) async {
    submittedStars = stars;
    submittedComment = comment;
    if (error != null) throw error!;

    return ApiOrderRating(
      orderId: orderId,
      stars: stars,
      comment: comment,
      createdAt: DateTime(2026, 10, 1),
    );
  }
}

Future<void> _pumpCard(
  WidgetTester tester,
  BookingRepository repository, {
  ApiOrderRating? initial,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [bookingRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        home: Scaffold(body: RatingCard(orderId: 'ord_1', initialRating: initial)),
      ),
    ),
  );
}

void main() {
  testWidgets('RatingStars memanggil onChanged dengan bintang yang ditekan', (tester) async {
    int? picked;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RatingStars(value: 0, onChanged: (value) => picked = value)),
      ),
    );

    // Bintang ke-3 (indeks 2) dari lima bintang kosong.
    await tester.tap(find.byIcon(Icons.star_outline_rounded).at(2));
    await tester.pump();

    expect(picked, 3);
  });

  testWidgets('RatingCard mengirim nilai lalu menjadi baca-saja', (tester) async {
    final repository = _RatingRepository();
    await _pumpCard(tester, repository);

    expect(find.text('Beri nilai perjalanan'), findsOneWidget);

    // Tombol kirim nonaktif sebelum ada bintang: menekannya tidak mengirim apa pun.
    await tester.tap(find.text('Kirim penilaian'));
    await tester.pump();
    expect(repository.submittedStars, isNull);

    // Pilih bintang ke-4, isi komentar, lalu kirim.
    await tester.tap(find.byType(InkResponse).at(3));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Ramah dan cepat');
    await tester.tap(find.text('Kirim penilaian'));
    await tester.pumpAndSettle();

    expect(repository.submittedStars, 4);
    expect(repository.submittedComment, 'Ramah dan cepat');

    // Berubah jadi baca-saja: tidak ada lagi tombol kirim.
    expect(find.text('Kirim penilaian'), findsNothing);
    expect(find.text('Terima kasih, penilaianmu terkirim.'), findsOneWidget);
    expect(find.text('4 dari 5'), findsOneWidget);
  });

  testWidgets('RatingCard read-only saat order sudah punya penilaian', (tester) async {
    await _pumpCard(
      tester,
      _RatingRepository(),
      initial: ApiOrderRating(orderId: 'ord_1', stars: 5, createdAt: DateTime(2026, 10, 1)),
    );

    expect(find.text('Penilaianmu'), findsOneWidget);
    expect(find.text('5 dari 5'), findsOneWidget);
    expect(find.text('Kirim penilaian'), findsNothing);
  });

  testWidgets('ORDER_ALREADY_RATED ditampilkan sebagai sudah dinilai', (tester) async {
    final repository = _RatingRepository(
      error: const ApiException(
        message: 'Order ini sudah dinilai.',
        code: 'ORDER_ALREADY_RATED',
        statusCode: 409,
        details: {
          'rating': {'order_id': 'ord_1', 'stars': 3, 'comment': null},
        },
      ),
    );

    await _pumpCard(tester, repository);

    await tester.tap(find.byType(InkResponse).at(2));
    await tester.pump();
    await tester.tap(find.text('Kirim penilaian'));
    await tester.pumpAndSettle();

    expect(find.text('Terima kasih, penilaianmu terkirim.'), findsOneWidget);
    expect(find.text('3 dari 5'), findsOneWidget);
  });
}
