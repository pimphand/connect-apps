// Beranda redesain mengikuti gambar `docs/redesain/customer_app/app_customer_home.png`
// (spesifikasi `docs/customer_app_redesign.md` §6.1). Lima hal yang dikunci:
// 1. sapaan waktu + nama profil tanpa baris lokasi,
// 2. kartu saldo (tap → tab Dompet) + empat aksi cepat yang benar-benar berjalan,
// 3. grid 7 butir (Motor, Mobil, Food "Segera", Alamat, Promo, Pengaturan,
//    Profil) dengan tujuan masing-masing + umpan balik tekan halus (§5.2),
// 4. bottom nav 4 tab (Promo kini layar penuh), tab aktif = lingkaran brand
//    yang muncul halus tanpa berpindah lintasan,
// 5. promo kosong → `EmptyState`, bukan spinner,
// 6. elemen masuk berjenjang `EnterIn` (maks 6, jeda 30 ms — §5.2).
//
// Repository/lokasi di-override supaya test tidak menyentuh jaringan, GPS asli,
// atau plugin platform.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect/app/app.dart';
import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/location/location_service.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/core/utils/formatters.dart';
import 'package:connect/core/widgets/crossfade_text.dart';
import 'package:connect/core/widgets/enter_in.dart';
import 'package:connect/features/activity/presentation/activity_screen.dart';
import 'package:connect/features/auth/data/auth_controller.dart';
import 'package:connect/features/home/data/home_data.dart';
import 'package:connect/features/wallet/presentation/topup_screen.dart';

const _profile = ApiCustomerProfile(
  id: '11111111-1111-4111-8111-111111111111',
  name: 'Ayu Lestari',
  email: 'ayu@example.com',
  phone: '081234567801',
  status: 'active',
  balance: 90000,
);

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.profile});

  final ApiCustomerProfile? profile;

  @override
  Future<ApiAuthSession> login({required String email, required String password}) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiCustomerProfile> me() async {
    if (profile == null) throw UnimplementedError();
    return profile!;
  }

  @override
  Future<ApiCustomerProfile> updateProfile({required String name, required String phone}) async {
    throw UnimplementedError();
  }

  @override
  Future<void> registerDevice({required String token, required String platform}) async {}

  @override
  Future<void> forgetDevice({required String token}) async {}

  @override
  Future<void> logout() async {}
}

/// GPS tidak diperlukan di uji ini — beranda tidak lagi menampilkan lokasi;
/// izin ditolak membuat provider berhenti tanpa menyentuh peta.
class _DeniedLocationService extends LocationService {
  @override
  Future<LocationPoint> getCurrentLocation() async =>
      throw LocationServiceException('Izin lokasi diperlukan');
}

/// Voucher bisa dikosongkan untuk mengunci perilaku EmptyState (§6.1.D).
class _VoucherBookingRepository extends MockBookingRepository {
  _VoucherBookingRepository({this.vouchers = const []});

  final List<ApiVoucher> vouchers;

  @override
  Future<List<ApiVoucher>> getAvailableVouchers({int? fare}) async => vouchers;
}

Future<void> _pumpHome(
  WidgetTester tester, {
  BookingRepository? bookingRepository,
}) async {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository(profile: _profile)),
      tokenStoreProvider.overrideWithValue(
        TokenStore(
          const FlutterSecureStorage(),
          accessToken: 'test-access',
          refreshToken: 'test-refresh',
        ),
      ),
      locationServiceProvider.overrideWithValue(_DeniedLocationService()),
      bookingRepositoryProvider.overrideWithValue(
        bookingRepository ?? MockBookingRepository(),
      ),
    ],
  );
  addTearDown(container.dispose);

  await container.read(authControllerProvider.notifier).restore();

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ConnectApp()),
  );
  await tester.pumpAndSettle();
  // Pemulihan order aktif (§37.17) memanggil riwayat begitu aplikasi menyala;
  // biarkan timer pemuatan itu habis sebelum test berakhir, kalau tidak
  // kerangka uji melaporkan "Timer is still pending".
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  // Beranda membaca alamat tersimpan dari SharedPreferences; di uji isinya
  // dikosongkan supaya penyimpanan perangkat tidak pernah dibutuhkan.
  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  testWidgets('sapaan = jenis waktu + nama profil, tanpa baris lokasi', (
    tester,
  ) async {
    await _pumpHome(tester);

    // "Selamat pagi, Ayu Lestari!" (teks kaya — nama tebal).
    expect(
      find.textContaining(
        '${greetingFor(DateTime.now())}, Ayu Lestari!',
        findRichText: true,
      ),
      findsOneWidget,
    );
    // Tidak ada lagi baris lokasi di header (§6.1.A).
    expect(find.text('Lokasi saat ini'), findsNothing);
    expect(find.text('Mencari lokasi…'), findsNothing);
    expect(find.text('-6.91750, 107.61910'), findsNothing);
  });

  testWidgets('kartu saldo: angka terformat, 4 aksi cepat, tap saldo → Dompet', (
    tester,
  ) async {
    await _pumpHome(tester);

    final balanceRow = find.byKey(const ValueKey('home-balance'));
    expect(balanceRow, findsOneWidget);
    expect(
      find.descendant(of: balanceRow, matching: find.text('Saldo')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: balanceRow,
        matching: find.text(formatRupiah(90000)),
      ),
      findsOneWidget,
      reason: 'saldo profil tampil terformat rupiah',
    );
    expect(
      find.descendant(of: balanceRow, matching: find.byType(CrossfadeText)),
      findsOneWidget,
      reason: 'angka saldo crossfade saat diperbarui (§6.1.B)',
    );

    // Empat aksi cepat §6.1.B — Isi Saldo, Riwayat, Dompet, Profil.
    for (final key in const [
      'home-quick-topup',
      'home-quick-history',
      'home-quick-wallet',
      'home-quick-profile',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    expect(find.text('Isi Saldo'), findsOneWidget);
    expect(find.text('Bayar'), findsNothing);
    expect(find.text('Lainnya'), findsNothing);

    // Tap baris saldo → tab Dompet terbuka dan tampil.
    await tester.tap(balanceRow);
    await tester.pumpAndSettle();
    expect(
      find.text('Riwayat isi saldo').hitTestable(),
      findsOneWidget,
      reason: 'tap saldo membuka tab Dompet (§6.1.E)',
    );
  });

  testWidgets('aksi "Isi Saldo" membuka layar isi saldo', (tester) async {
    await _pumpHome(tester);

    await tester.tap(find.byKey(const ValueKey('home-quick-topup')));
    await tester.pumpAndSettle();

    expect(find.byType(TopUpScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('grid 7 butir sesuai §6.1.C dengan tujuan benar', (
    tester,
  ) async {
    await _pumpHome(tester);

    // 2 layanan server + 5 pintasan fitur (Food masih "Segera") = 7 butir.
    for (final id in const [
      'grid-motor',
      'grid-car',
      'grid-food',
      'grid-addresses',
      'grid-promo',
      'grid-settings',
      'grid-profile',
    ]) {
      expect(find.byKey(ValueKey(id)), findsOneWidget, reason: id);
    }
    expect(find.text('Motor'), findsOneWidget);
    expect(find.text('Mobil'), findsOneWidget);

    // Riwayat pindah ke aksi cepat kartu saldo: tap → tab Aktivitas.
    await tester.tap(find.byKey(const ValueKey('home-quick-history')));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('Food bertanda "Segera" — tap menampilkan pesan, bukan navigasi', (
    tester,
  ) async {
    await _pumpHome(tester);

    // Lencana kecil di kanan atas ikon Food.
    expect(find.text('Segera'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('grid-food')));
    await tester.pump(); // mulai animasi masuk SnackBar
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Fitur Food segera hadir.'), findsOneWidget);
    expect(find.byType(ActivityScreen), findsNothing);
    expect(find.text('Motor'), findsOneWidget, reason: 'masih di beranda');

    // Biarkan SnackBar habis supaya tidak ada timer tersisa di akhir test.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('bottom nav 4 tab, tab aktif lingkaran — bukan pill lintasan', (
    tester,
  ) async {
    await _pumpHome(tester);

    final nav = find.byType(BottomNavigationBar);
    expect(nav, findsOneWidget);
    // Promo bukan tab lagi (12 Okt 2026) — dibuka dari grid sebagai layar penuh.
    for (final label in const [
      'Beranda',
      'Aktivitas',
      'Dompet',
      'Pengaturan',
    ]) {
      expect(
        find.descendant(of: nav, matching: find.text(label)),
        findsOneWidget,
        reason: 'tab $label',
      );
    }

    // Satu-satunya lingkaran di nav = tab aktif yang sedang menyala (§6.1.E).
    final circles = find.descendant(
      of: nav,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
    );
    expect(circles, findsOneWidget, reason: 'tab aktif = satu lingkaran brand');

    // Ketuk tab Dompet → tampil.
    await tester.tap(find.descendant(of: nav, matching: find.text('Dompet')));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat isi saldo').hitTestable(), findsOneWidget);
  });

  testWidgets('promo kosong → EmptyState, bukan spinner', (tester) async {
    await _pumpHome(
      tester,
      bookingRepository: _VoucherBookingRepository(vouchers: const []),
    );

    // Seksi promo ada di bawah lipatan layar — `CustomScrollView` baru membangun
    // sliver setelah digeser mendekat (cache extent).
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada promo untukmu'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // Seksi promo berganti isi lewat crossfade, bukan tempes (§5.2).
    expect(find.byType(AnimatedSwitcher), findsWidgets);
  });

  testWidgets('elemen beranda masuk berjenjang — maks 6 EnterIn, jeda 30 ms', (
    tester,
  ) async {
    await _pumpHome(tester);

    List<int> delays() => [
          for (final e in tester.widgetList<EnterIn>(find.byType(EnterIn)))
            e.delay.inMilliseconds,
        ]..sort();

    // Di atas lipatan: header, kartu saldo, dan grid sudah terbangun lebih dulu.
    final aboveFold = delays();
    expect(aboveFold.first, 0, reason: 'elemen pertama mulai seketika');
    expect(aboveFold, containsAll(<int>[0, 30, 60]));
    for (final d in aboveFold) {
      expect(d % 30, 0, reason: 'jeda kelipatan 30 ms (§5.2)');
    }

    // Setelah digeser penuh, seksi promo & alamat tersimpan ikut masuk
    // berjenjang (sliver di luar lipatan tidak terbangun — karena itu yang
    // diperiksa: keteraturan jeda dan batas elemen, bukan jumlah serentak).
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();

    final below = delays();
    expect(
      below,
      containsAll(<int>[90, 120]),
      reason: 'promo & alamat tersimpan ikut masuk berjenjang',
    );
    for (final d in below) {
      expect(d % 30, 0, reason: 'jeda kelipatan 30 ms (§5.2)');
      expect(
        d,
        lessThanOrEqualTo(120),
        reason: 'maks 6 elemen — jeda terbesar 120 ms (§5.2)',
      );
    }
  });

  testWidgets('tile grid mengecil halus 0,98 saat disentuh (PressScale)', (
    tester,
  ) async {
    await _pumpHome(tester);

    final tile = find.byKey(const ValueKey('grid-motor'));
    final gesture = await tester.startGesture(tester.getCenter(tile));
    await tester.pump();

    // `PressScale` membungkus tile dari luar — skalanya nenek moyang tile.
    final animatedScale = find.ancestor(
      of: tile,
      matching: find.byType(AnimatedScale),
    );

    var scale = tester.widget<AnimatedScale>(animatedScale);
    expect(scale.scale, 0.98, reason: 'tekan halus §5.2 menular ke tile grid');

    // Dibatalkan, bukan dilepas: tap yang tuntas akan membuka layar booking.
    await gesture.cancel();
    await tester.pumpAndSettle();

    scale = tester.widget<AnimatedScale>(animatedScale);
    expect(scale.scale, 1, reason: 'tile kembali utuh saat dilepas');
  });
}
