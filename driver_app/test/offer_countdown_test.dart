// Hitung mundur jendela tawaran: pembulatan sisa detik, ambang kegentingan, kalimat penegas,
// dan bagian bilah kemajuan. Murni — diuji tanpa membangun layar, sama seperti
// `offerAcceptOutcome`/`offerDeclineOutcome`.

import 'package:flutter_test/flutter_test.dart';

import 'package:connect_driver/features/offers/data/offer_countdown.dart';

void main() {
  final now = DateTime.utc(2026, 10, 2, 8, 0, 0);

  OfferCountdownView viewIn(int seconds, {int window = 15}) => OfferCountdownView.from(
    expiresAt: now.add(Duration(seconds: seconds)),
    now: now,
    total: Duration(seconds: window),
  );

  group('sisa detik', () {
    test('dibulatkan ke atas supaya detik penuh pertama terbaca 15, bukan 14', () {
      final view = OfferCountdownView.from(
        expiresAt: now.add(const Duration(milliseconds: 14900)),
        now: now,
        total: const Duration(seconds: 15),
      );

      expect(view.seconds, 15);
      expect(view.label, 'Tersisa 15 detik');
    });

    test('jendela yang sudah lewat menjadi nol detik, bukan angka negatif', () {
      final view = OfferCountdownView.from(
        expiresAt: now.subtract(const Duration(seconds: 3)),
        now: now,
        total: const Duration(seconds: 15),
      );

      expect(view.seconds, 0);
      expect(view.urgency, OfferCountdownUrgency.critical);
    });
  });

  group('ambang kegentingan', () {
    test('di atas 5 detik masih tenang dan tanpa kalimat penegas', () {
      final view = viewIn(6);

      expect(view.urgency, OfferCountdownUrgency.calm);
      expect(view.hint, isNull);
    });

    test('5 detik mulai mendesak', () {
      final view = viewIn(offerExpirySoonSeconds);

      expect(view.urgency, OfferCountdownUrgency.soon);
      expect(view.hint, 'Segera putuskan');
    });

    test('3 detik menjadi kritis', () {
      final view = viewIn(offerExpiryCriticalSeconds);

      expect(view.urgency, OfferCountdownUrgency.critical);
      expect(view.hint, 'Hampir habis');
    });

    test('ambangnya inklusif di kedua batas', () {
      expect(viewIn(offerExpirySoonSeconds + 1).urgency, OfferCountdownUrgency.calm);
      expect(viewIn(offerExpiryCriticalSeconds + 1).urgency, OfferCountdownUrgency.soon);
    });
  });

  group('bagian bilah kemajuan', () {
    test('penuh di awal jendela lalu menipis seiring waktu', () {
      expect(viewIn(15, window: 15).fraction, 1.0);
      expect(viewIn(10, window: 15).fraction, closeTo(0.667, 0.01));
      expect(viewIn(5, window: 15).fraction, closeTo(0.333, 0.01));
    });

    test('tidak pernah melewati batas walau sisa lebih besar dari jendelanya', () {
      // Terjadi saat kartu baru terlihat beberapa detik setelah tawaran dibuat.
      expect(viewIn(30, window: 15).fraction, 1.0);
      expect(viewIn(-2, window: 15).fraction, 0.0);
    });

    test('jendela tanpa panjang tidak membagi nol', () {
      final view = OfferCountdownView.from(
        expiresAt: now.add(const Duration(seconds: 4)),
        now: now,
        total: Duration.zero,
      );

      expect(view.fraction, 1.0);
    });
  });

  group('isExpired', () {
    test('tepat pada batasnya sudah dianggap habis', () {
      expect(OfferCountdownView.isExpired(expiresAt: now, now: now), isTrue);
      expect(
        OfferCountdownView.isExpired(
          expiresAt: now.add(const Duration(seconds: 1)),
          now: now,
        ),
        isFalse,
      );
    });
  });
}
