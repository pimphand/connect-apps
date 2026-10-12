// Beranda pasca-redesain (`docs/customer_app_redesign.md` §6.1): **baris
// lokasi dihapus dari header** — gambar referensi tidak memilikinya — tetapi
// GPS tetap dibaca sekali di beranda (prewarm) supaya layar booking memakai
// pembacaan yang sama.
//
// Dua kondisi yang dikunci:
// 1. lokasi terbaca → header menampilkan sapaan waktu + nama profil, tanpa
//    nama kota hard-coded maupun "Mencari lokasi…";
// 2. izin lokasi ditolak/GPS mati → beranda tetap bisa dipakai dan tidak ada
//    koordinat mentah yang bocor ke UI.
//
// Repository, lokasi, dan peta di-override supaya test tidak menyentuh jaringan,
// GPS asli, atau plugin platform.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect/app/app.dart';
import 'package:connect/core/data/mock_booking_repository.dart';
import 'package:connect/core/location/location_service.dart';
import 'package:connect/core/maps/map_service.dart';
import 'package:connect/core/maps/map_types.dart';
import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/network/token_store.dart';
import 'package:connect/core/repositories/auth_repository.dart';
import 'package:connect/core/repositories/booking_repository.dart';
import 'package:connect/features/auth/data/auth_controller.dart';
import 'package:connect/features/home/data/home_data.dart';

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

/// Lokasi perangkat tiruan — `LocationPoint` (models.dart) bukan `LocationResult`.
class _FakeLocationService extends LocationService {
  _FakeLocationService({this.denied = false});

  final bool denied;

  /// Berapa kali GPS dibaca — dipakai untuk membuktikan beranda & layar booking
  /// memakai satu pembacaan yang sama.
  int calls = 0;

  @override
  Future<LocationPoint> getCurrentLocation() async {
    calls++;
    if (denied) throw LocationServiceException('Izin lokasi diperlukan');
    return const LocationPoint(
      latitude: -6.9175,
      longitude: 107.6191,
      address: 'Lokasi saat ini',
    );
  }
}

/// Hanya reverse geocode yang dipakai header beranda.
class _FixedMapService implements MapService {
  @override
  Future<LocationResult> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async => LocationResult(
    latitude: latitude,
    longitude: longitude,
    address: 'Jl. Asia Afrika No. 1, Cikawao, Lengkong, Bandung, Jawa Barat, 40261, Indonesia',
    label: 'Cikawao, Bandung',
  );

  @override
  Future<List<LocationResult>> search(String query) async => const [];

  @override
  Future<LocationResult> searchLocation(String query) async =>
      throw const MapServiceException('tidak dipakai');

  @override
  Future<RouteResult> getRoute({
    required LocationResult origin,
    required LocationResult destination,
  }) async => RouteResult(
    distanceMeters: 2400,
    durationSeconds: 480,
    points: [
      MapPoint(latitude: origin.latitude, longitude: origin.longitude),
      MapPoint(latitude: destination.latitude, longitude: destination.longitude),
    ],
  );
}

const _profile = ApiCustomerProfile(
  id: '11111111-1111-4111-8111-111111111111',
  name: 'Ayu Lestari',
  email: 'ayu@example.com',
  phone: '081234567801',
  status: 'active',
  balance: 90000,
);

Future<void> _pumpHome(
  WidgetTester tester, {
  required LocationService location,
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
      locationServiceProvider.overrideWithValue(location),
      mapServiceProvider.overrideWithValue(_FixedMapService()),
      // Layar booking dibuka di test terakhir → jangan sentuh jaringan.
      bookingRepositoryProvider.overrideWithValue(MockBookingRepository()),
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
  // Beranda membaca alamat tersimpan dari SharedPreferences; di uji isinya dikosongkan supaya
  // penyimpanan perangkat tidak pernah dibutuhkan (dan spinner-nya tidak menggantung).
  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  testWidgets('header beranda menampilkan sapaan waktu + nama, tanpa lokasi', (
    tester,
  ) async {
    await _pumpHome(tester, location: _FakeLocationService());

    // Sapaan "Selamat pagi, Ayu Lestari!" — jenis waktu dari jam perangkat,
    // nama dari profil (teks kaya, nama dicetak tebal §6.1.A).
    expect(
      find.textContaining(
        '${greetingFor(DateTime.now())}, Ayu Lestari!',
        findRichText: true,
      ),
      findsOneWidget,
    );
    // Baris lokasi tidak ada lagi; nama kota hard-code tetap tidak boleh muncul.
    expect(find.text('Cikawao, Bandung'), findsNothing);
    expect(find.text('Bandung'), findsNothing);
    expect(find.text('Mencari lokasi…'), findsNothing);
  });

  testWidgets('aksi cepat kartu saldo hanya berisi yang berjalan', (tester) async {
    await _pumpHome(tester, location: _FakeLocationService());

    // Empat aksi §6.1.B: Isi Saldo, Riwayat, Dompet, Profil.
    // "Profil" muncul dua kali (aksi cepat + grid) dan "Dompet" dua (aksi
    // cepat + label tab nav); "Riwayat" kini hanya di aksi cepat — sudah
    // tidak ada di grid.
    expect(find.text('Isi Saldo'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Dompet'), findsNWidgets(2));
    expect(find.text('Profil'), findsNWidgets(2));
    expect(find.text('Bantuan'), findsNothing);
    expect(find.text('Bayar'), findsNothing);
    expect(find.text('Lainnya'), findsNothing);
  });

  testWidgets('izin lokasi ditolak → beranda tetap normal, tanpa koordinat', (
    tester,
  ) async {
    await _pumpHome(tester, location: _FakeLocationService(denied: true));

    // Baris lokasi tidak ada lagi di header (§6.1.A); tidak ada koordinat mentah.
    expect(find.text('Lokasi saat ini'), findsNothing);
    expect(find.text('Cikawao, Bandung'), findsNothing);
    expect(find.text('-6.91750, 107.61910'), findsNothing);

    // Beranda tetap berfungsi normal.
    expect(
      find.textContaining('Ayu Lestari', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Motor'), findsOneWidget);
  });

  testWidgets('beranda → booking memakai satu pembacaan GPS yang sama', (tester) async {
    final location = _FakeLocationService();
    await _pumpHome(tester, location: location);

    expect(location.calls, 1);

    // Buka layar booking dari kartu layanan di beranda.
    await tester.ensureVisible(find.text('Motor'));
    await tester.pump();
    await tester.tap(find.text('Motor'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // Bekas pembacaan di beranda dipakai ulang: titik jemput langsung terisi
    // tanpa GPS dibaca lagi.
    expect(location.calls, 1);
    expect(find.textContaining('Jl. Asia Afrika No. 1'), findsOneWidget);
  });
}
