// Header beranda harus memakai **lokasi penumpang saat ini** (GPS + reverse
// geocode), bukan nama kota yang dipatok di kode.
//
// Dua kondisi yang dikunci:
// 1. lokasi terbaca → header menampilkan nama tempat singkat (mis. "Cikawao,
//    Bandung"), bukan "Bandung" hard-coded;
// 2. izin lokasi ditolak/GPS mati → header menampilkan teks netral dan aplikasi
//    tetap bisa dipakai (tidak ada koordinat mentah yang bocor ke UI).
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
}

void main() {
  // Beranda membaca alamat tersimpan dari SharedPreferences; di uji isinya dikosongkan supaya
  // penyimpanan perangkat tidak pernah dibutuhkan (dan spinner-nya tidak menggantung).
  setUp(() => SharedPreferences.setMockInitialValues(const {}));

  testWidgets('header beranda menampilkan lokasi saat ini', (tester) async {
    await _pumpHome(tester, location: _FakeLocationService());

    expect(find.text('Cikawao, Bandung'), findsOneWidget);
    // Nama kota hard-code sebelumnya tidak boleh muncul lagi.
    expect(find.text('Bandung'), findsNothing);
    expect(find.text('Mencari lokasi…'), findsNothing);
  });

  testWidgets('kartu saldo beranda hanya menawarkan Isi saldo', (tester) async {
    await _pumpHome(tester, location: _FakeLocationService());

    // "Bayar" dan "Lainnya" dulu tombol yang tidak membawa ke mana-mana; sekarang dibuang
    // supaya yang tampil hanya aksi yang benar-benar berjalan.
    expect(find.text('Isi saldo'), findsOneWidget);
    expect(find.text('Bayar'), findsNothing);
    expect(find.text('Lainnya'), findsNothing);
  });

  testWidgets('izin lokasi ditolak → header memakai teks netral, tanpa koordinat', (tester) async {
    await _pumpHome(tester, location: _FakeLocationService(denied: true));

    expect(find.text('Lokasi saat ini'), findsOneWidget);
    expect(find.text('Cikawao, Bandung'), findsNothing);
    expect(find.text('-6.91750, 107.61910'), findsNothing);

    // Beranda tetap berfungsi normal.
    expect(find.textContaining('Ayu Lestari'), findsOneWidget);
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
