// Tombol Tolak + hilangnya tawaran setelah jendela waktunya.
//
// Yang diuji di sini murni logika yang menentukan perilaku kartu: membaca `expires_at` dari
// dua bentuk wire, membuang kartu yang jendelanya lewat, mengunci tombol saat satu aksi
// berjalan, dan pemetaan kode galat `decline`.

import 'package:flutter_test/flutter_test.dart';

import 'package:connect_driver/core/models/api_models.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:connect_driver/features/offers/data/offers_data.dart';

DriverOffer offer({DateTime? expiresAt, String id = 'ord_1'}) => DriverOffer(
  id: id,
  code: id.toUpperCase(),
  status: OrderStatus.searchingDriver,
  serviceType: 'ojek',
  pickup: const ApiLocation(address: 'A', lat: -6.9, lng: 107.6),
  drop: const ApiLocation(address: 'B', lat: -6.8, lng: 107.7),
  distanceMeters: 3000,
  total: 15000,
  paymentMethod: 'cash',
  expiresAt: expiresAt,
);

void main() {
  group('DriverOffer.expires_at', () {
    test('dibaca dari payload kanal order.available', () {
      final parsed = DriverOffer.fromChannelJson({
        'order_id': 'ord_1',
        'code': 'ORD-1',
        'service_type': 'ojek',
        'status': 'searching_driver',
        'pickup': {'address': 'A', 'lat': -6.9, 'lng': 107.6},
        'drop': {'address': 'B', 'lat': -6.8, 'lng': 107.7},
        'expires_at': '2026-10-02T08:00:15.000Z',
      });

      expect(parsed.expiresAt, DateTime.utc(2026, 10, 2, 8, 0, 15));
    });

    test('dibaca juga dari snapshot daftar, dan boleh hilang', () {
      final withExpiry = DriverOffer.tryFromJson({
        'id': 'ord_1',
        'code': 'ORD-1',
        'service_type': 'ojek',
        'status': 'searching_driver',
        'pickup': {'address': 'A', 'lat': -6.9, 'lng': 107.6},
        'drop': {'address': 'B', 'lat': -6.8, 'lng': 107.7},
        'expires_at': '2026-10-02T08:00:15.000Z',
      });
      expect(withExpiry!.expiresAt, isNotNull);

      final withoutExpiry = DriverOffer.tryFromJson({
        'id': 'ord_2',
        'code': 'ORD-2',
        'service_type': 'ojek',
        'status': 'searching_driver',
        'pickup': {'address': 'A', 'lat': -6.9, 'lng': 107.6},
        'drop': {'address': 'B', 'lat': -6.8, 'lng': 107.7},
      });
      expect(withoutExpiry!.expiresAt, isNull);
      expect(withoutExpiry.secondsUntilExpiry(DateTime.now()), isNull);
    });

    test('sisa detik dihitung dari selisih waktu', () {
      final now = DateTime.utc(2026, 10, 2, 8, 0, 0);
      final item = offer(expiresAt: now.add(const Duration(seconds: 15)));

      expect(item.secondsUntilExpiry(now), 15);
    });
  });

  group('OffersState.unexpiredOffers', () {
    test('membuang kartu yang jendelanya sudah lewat', () {
      final now = DateTime.now();
      final state = OffersState(
        offers: [
          offer(id: 'ord_lewat', expiresAt: now.subtract(const Duration(seconds: 1))),
          offer(id: 'ord_aktif', expiresAt: now.add(const Duration(seconds: 10))),
          offer(id: 'ord_tanpa_batas'),
        ],
      );

      expect(
        state.unexpiredOffers.map((item) => item.id),
        ['ord_aktif', 'ord_tanpa_batas'],
      );
    });
  });

  group('OffersState penguncian aksi', () {
    test('menolak mengunci kartu lain seperti menerima', () {
      const initial = OffersState(decliningOrderId: 'ord_1');

      expect(initial.isDeclining('ord_1'), isTrue);
      expect(initial.isBusy, isTrue);
      expect(initial.isAccepting('ord_1'), isFalse);
    });

    test('copyWith bisa membersihkan kunci menolak', () {
      const initial = OffersState(decliningOrderId: 'ord_1');

      expect(initial.copyWith(clearDeclining: true).decliningOrderId, isNull);
      // `null` biasa berarti "jangan diubah", bukan "kosongkan".
      expect(initial.copyWith().decliningOrderId, 'ord_1');
    });
  });

  group('offerDeclineOutcome', () {
    test('order yang sudah hilang/tidak bisa diambil menghapus kartu', () {
      for (final code in const ['NOT_FOUND', 'ORDER_INVALID_STATUS']) {
        expect(offerDeclineOutcome(code).gone, isTrue, reason: code);
        expect(offerDeclineOutcome(code).notice, isNotNull, reason: code);
      }
    });

    test('akun belum aktif mempertahankan kartu', () {
      final outcome = offerDeclineOutcome('DRIVER_NOT_ACTIVE');

      expect(outcome.gone, isFalse);
      expect(outcome.notice, isNotNull);
    });

    test('kode asing tidak menghapus kartu dan tidak berpesan', () {
      final outcome = offerDeclineOutcome('ENTAH_KODE_BARU');

      expect(outcome.gone, isFalse);
      expect(outcome.notice, isNull);
    });
  });
}
