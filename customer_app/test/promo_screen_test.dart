// Layar Promo menampilkan voucher milik penumpang lewat
// `GET /api/v1/vouchers/available` **tanpa** `?fare=`, karena pengguna belum
// memilih rute.
//
// Dua hal yang dikunci di sini:
// 1. panggilan tanpa tarif diterima server dan kartu voucher tetap tampil rapi —
//    server mengirim `discount: null`, jadi kartu harus memakai manfaat voucher
//    apa adanya (`Rp 5.000` untuk potongan tetap, `20%` untuk persentase), bukan
//    angka persen yang dibaca sebagai rupiah;
// 2. pesan error dari server ditampilkan apa adanya, bukan pesan generik.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/network/api_exception.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/promo/presentation/promo_screen.dart';

/// Voucher seperti balasan server tanpa `?fare=`: `discount` bernilai null.
const _vouchersWithoutFare = <ApiVoucher>[
  ApiVoucher(
    id: 'v1',
    code: 'BARU5K',
    description: 'Potongan Rp 5.000 untuk pengguna baru',
    type: 'fixed',
    value: 5000,
    minFare: 15000,
    quota: 100,
    usedCount: 4,
    isActive: true,
  ),
  ApiVoucher(
    id: 'v2',
    code: 'AKHIRPEKAN',
    description: 'Diskon 20% akhir pekan',
    type: 'percent',
    value: 20,
    maxDiscount: 20000,
    minFare: 25000,
    quota: 100,
    usedCount: 10,
    isActive: true,
  ),
];

class _VoucherRepository extends MockBookingRepository {
  _VoucherRepository({this.vouchers = _vouchersWithoutFare, this.error});

  final List<ApiVoucher> vouchers;
  final ApiException? error;

  /// Argumen `fare` yang dipakai layar Promo — harus null (tanpa tarif).
  int? calls = -1;
  bool called = false;

  @override
  Future<List<ApiVoucher>> getAvailableVouchers({int? fare}) async {
    called = true;
    calls = fare;
    if (error != null) throw error!;
    return vouchers;
  }
}

Future<void> _pumpPromo(
  WidgetTester tester,
  BookingRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [bookingRepositoryProvider.overrideWithValue(repository)],
      child: const MaterialApp(home: PromoScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('memuat voucher tanpa tarif dan menampilkan manfaatnya', (
    tester,
  ) async {
    final repository = _VoucherRepository();
    await _pumpPromo(tester, repository);

    // Panggilan memang tanpa `?fare=` — inilah yang dulu membuat server menolak
    // dengan "Data yang dikirim tidak lengkap atau tidak valid."
    expect(repository.called, isTrue);
    expect(repository.calls, isNull);

    expect(find.text('Voucher Tersedia'), findsOneWidget);
    expect(find.text('BARU5K'), findsOneWidget);
    expect(find.text('AKHIRPEKAN'), findsOneWidget);

    // Manfaat ditampilkan apa adanya, bukan `discount` (null) sebagai rupiah.
    expect(find.text('5K'), findsOneWidget);
    expect(find.text('20%'), findsOneWidget);
    expect(find.text('Min. transaksi Rp 15.000'), findsOneWidget);
    expect(find.text('Min. transaksi Rp 25.000'), findsOneWidget);
  });

  testWidgets('memakai nominal diskon saat tarifnya diketahui', (tester) async {
    final repository = _VoucherRepository(
      vouchers: const [
        ApiVoucher(
          id: 'v1',
          code: 'BARU5K',
          description: 'Potongan Rp 5.000',
          type: 'fixed',
          value: 5000,
          discount: 3000,
        ),
      ],
    );
    await _pumpPromo(tester, repository);

    // `discount` (hasil hitung server untuk tarif tertentu) yang dipakai.
    expect(find.text('3K'), findsOneWidget);
    expect(find.text('5K'), findsNothing);
  });

  testWidgets('daftar kosong menampilkan keadaan kosong, bukan error', (
    tester,
  ) async {
    await _pumpPromo(tester, _VoucherRepository(vouchers: const []));

    expect(find.text('Belum ada voucher'), findsOneWidget);
    expect(find.text('Voucher baru akan muncul di sini'), findsOneWidget);
  });

  testWidgets('pesan error server ditampilkan apa adanya', (tester) async {
    await _pumpPromo(
      tester,
      _VoucherRepository(
        error: const ApiException(
          code: 'VALIDATION_ERROR',
          message: 'Data yang dikirim tidak lengkap atau tidak valid.',
          statusCode: 400,
        ),
      ),
    );

    expect(
      find.textContaining('Data yang dikirim tidak lengkap'),
      findsOneWidget,
    );
    // Pengguna bisa mencoba ulang tanpa menutup layar.
    expect(find.text('Coba lagi'), findsOneWidget);
  });
}
