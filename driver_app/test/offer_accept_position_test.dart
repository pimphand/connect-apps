// Regresi: "Posisi kamu sudah lama tidak diperbarui" saat driver menerima order lagi setelah
// menyelesaikan perjalanan.
//
// Asal-usulnya: server menilai jarak driver ke titik jemput dari posisi yang **tersimpan**, dan
// menolaknya dengan `DRIVER_POSITION_STALE` begitu laporan terakhir lebih tua dari 5 menit.
// Sementara itu stream GPS memakai `distanceFilter` 10 m, sehingga driver yang berhenti bergerak
// (persis keadaan setelah satu order diselesaikan) berhenti melapor — jadi makin lama menunggu,
// makin pasti ditolak.
//
// Yang dikunci di sini: (a) pelapor lokasi bisa dimintai satu laporan tepat waktu dan tahu kapan
// laporannya sudah cukup segar, (b) ACC mengirim laporan itu **sebelum** meminta order, dan (c)
// penolakan karena posisi diulang sekali dengan laporan yang dipaksa baru — bukan diserahkan ke
// pengguna sebagai "tunggu sebentar lalu coba lagi".

import 'package:connect_driver/app/config/app_config.dart';
import 'package:connect_driver/core/location/location_service.dart';
import 'package:connect_driver/core/models/api_models.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:connect_driver/core/network/api_exception.dart';
import 'package:connect_driver/core/realtime/realtime_service.dart';
import 'package:connect_driver/core/repositories/driver_repository.dart';
import 'package:connect_driver/features/driver/data/driver_data.dart';
import 'package:connect_driver/features/offers/data/offers_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

/// Repository tiruan: hanya dua panggilan yang dipakai di uji ini, sisanya **melempar**
/// (`noSuchMethod`) supaya uji gagal keras kalau ada endpoint lain yang tanpa sengaja dipanggil.
class _FakeRepository implements DriverRepository {
  _FakeRepository({this.acceptErrors = const []});

  /// Kode galat yang dikembalikan `acceptOrder`, berurutan; setelah habis, ACC berhasil.
  final List<String> acceptErrors;

  int acceptCalls = 0;
  int reportCalls = 0;

  /// Laporan yang gagal (mis. jaringan putus) — dipakai menguji bahwa kegagalan tidak membuat
  /// klien mengira posisinya sudah segar.
  bool reportFails = false;

  @override
  Future<ApiOrder> acceptOrder(String orderId) async {
    final index = acceptCalls++;
    if (index < acceptErrors.length) {
      throw ApiException(
        message: 'Posisi kamu sudah lama tidak diperbarui. Tunggu sebentar lalu coba lagi.',
        code: acceptErrors[index],
        statusCode: 422,
      );
    }

    return ApiOrder(
      id: orderId,
      code: orderId.toUpperCase(),
      status: OrderStatus.driverAssigned,
      serviceType: 'ojek',
      pickup: const ApiLocation(address: 'A', lat: -6.9, lng: 107.6),
      drop: const ApiLocation(address: 'B', lat: -6.8, lng: 107.7),
    );
  }

  @override
  Future<void> reportLocation({required double lat, required double lng}) async {
    reportCalls++;
    if (reportFails) throw const ApiException(message: 'Tidak ada koneksi internet', code: 'OFFLINE');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} tidak dipakai di uji ini');
}

/// Layanan lokasi tiruan: satu posisi tetap, tanpa stream (stream tidak dibutuhkan uji ini).
class _FakeLocation extends LocationService {
  int reads = 0;

  @override
  Future<LocationPoint> getCurrentLocation() async {
    reads++;
    return const LocationPoint(latitude: -6.9175, longitude: 107.6191, address: 'Bandung');
  }

  @override
  Stream<Position> positionStream() => const Stream.empty();
}

/// Kanal realtime tiruan: uji ini tidak menyentuh kanal sama sekali, jadi seluruh stream-nya
/// kosong dan sambungan apa pun **melempar** — kalau `accept` diam-diam menyambung kanal,
/// ujinya gagal, bukan lewat begitu saja.
class _FakeRealtime implements RealtimeService {
  @override
  Stream<OrderChannelEvent> get events => const Stream.empty();

  @override
  Stream<DriverFeedEvent> get offerEvents => const Stream.empty();

  @override
  Stream<RealtimeConnectionState> get connectionState => const Stream.empty();

  @override
  RealtimeConnectionState get state => RealtimeConnectionState.idle;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} tidak dipakai di uji ini');
}

DriverOffer _offer({String id = 'ord_1'}) => DriverOffer(
  id: id,
  code: id.toUpperCase(),
  status: OrderStatus.searchingDriver,
  serviceType: 'ojek',
  pickup: const ApiLocation(address: 'A', lat: -6.9, lng: 107.6),
  drop: const ApiLocation(address: 'B', lat: -6.8, lng: 107.7),
  distanceMeters: 3000,
  total: 15000,
  paymentMethod: 'cash',
);

void main() {
  group('DriverLocationReporter.ensureFresh', () {
    test('mengirim posisi saat ini kalau belum ada laporan yang layak', () async {
      final repository = _FakeRepository();
      final location = _FakeLocation();
      final reporter = DriverLocationReporter(repository, location);

      await reporter.ensureFresh();

      expect(location.reads, 1);
      expect(repository.reportCalls, 1);
    });

    test('tidak mengirim apa pun selama laporan terakhir masih segar', () async {
      final repository = _FakeRepository();
      final location = _FakeLocation();
      final reporter = DriverLocationReporter(repository, location);

      await reporter.ensureFresh();
      await reporter.ensureFresh();

      // Driver yang sedang bergerak sudah dilaporkan stream GPS tiap ±5 detik; meminta ACC
      // tidak boleh menambah permintaan lokasi di atas itu.
      expect(location.reads, 1);
      expect(repository.reportCalls, 1);
      expect(AppConfig.locationFreshForAction.inSeconds, lessThan(5 * 60));
    });

    test('force selalu mengirim laporan baru', () async {
      final repository = _FakeRepository();
      final location = _FakeLocation();
      final reporter = DriverLocationReporter(repository, location);

      await reporter.ensureFresh();
      await reporter.ensureFresh(force: true);

      // Dipakai setelah server **tetap** menolak: laporan sebelumnya bisa saja tidak sampai.
      expect(repository.reportCalls, 2);
    });

    test('laporan yang gagal tidak dianggap segar', () async {
      final repository = _FakeRepository()..reportFails = true;
      final location = _FakeLocation();
      final reporter = DriverLocationReporter(repository, location);

      await reporter.ensureFresh();
      expect(repository.reportCalls, 1);

      repository.reportFails = false;
      await reporter.ensureFresh();

      expect(repository.reportCalls, 2);
    });
  });

  group('OffersController.accept dengan posisi', () {
    OffersController build(
      _FakeRepository repository,
      DriverLocationReporter reporter, {
      void Function(String orderId)? onAccepted,
    }) => OffersController(
      repository: repository,
      realtime: _FakeRealtime(),
      onAccepted: onAccepted,
      onForcedOffline: () {},
      ensureFreshPosition: ({bool force = false}) => reporter.ensureFresh(force: force),
    );

    test('posisi dikirim lebih dulu, sebelum order diminta', () async {
      final repository = _FakeRepository();
      final reporter = DriverLocationReporter(repository, _FakeLocation());
      final controller = build(repository, reporter);

      final accepted = await controller.accept(_offer());

      expect(accepted, isTrue);
      expect(repository.acceptCalls, 1);
      expect(repository.reportCalls, 1);
    });

    test('penolakan DRIVER_POSITION_STALE diulang sekali dengan laporan paksa', () async {
      final repository = _FakeRepository(acceptErrors: const ['DRIVER_POSITION_STALE']);
      final reporter = DriverLocationReporter(repository, _FakeLocation());
      final controller = build(repository, reporter);

      final accepted = await controller.accept(_offer());

      expect(accepted, isTrue);
      expect(repository.acceptCalls, 2);
      // Satu laporan sebelum percobaan pertama, satu lagi dipaksa setelah ditolak.
      expect(repository.reportCalls, 2);
    });

    test('DRIVER_POSITION_UNKNOWN juga diulang dengan laporan baru', () async {
      final repository = _FakeRepository(acceptErrors: const ['DRIVER_POSITION_UNKNOWN']);
      final reporter = DriverLocationReporter(repository, _FakeLocation());
      final controller = build(repository, reporter);

      expect(await controller.accept(_offer()), isTrue);
      expect(repository.acceptCalls, 2);
    });

    test('penolakan posisi yang menetap berhenti di dua percobaan, tanpa menyuruh menunggu', () async {
      final repository = _FakeRepository(
        acceptErrors: const ['DRIVER_POSITION_STALE', 'DRIVER_POSITION_STALE'],
      );
      final reporter = DriverLocationReporter(repository, _FakeLocation());
      final controller = build(repository, reporter);

      final accepted = await controller.accept(_offer());

      expect(accepted, isFalse);
      expect(repository.acceptCalls, 2, reason: 'tidak boleh mencoba tanpa batas');
      expect(controller.state.acceptingOrderId, isNull);
      // Kartunya tetap ada (kode posisi tidak pernah `gone`, lihat `offerAcceptOutcome`), jadi
      // yang muncul adalah pesan sekali-tampil, bukan galat merah di bawah daftar — dan
      // pesannya tidak lagi menyarankan menunggu, karena menunggu tidak memperbarui posisi.
      expect(controller.state.errorMessage, isNull);
      expect(controller.state.notice, isNot(contains('Tunggu sebentar')));
      expect(controller.state.notice, contains('GPS'));
    });

    test('kode galat lain tidak diulang dan tetap menghilangkan kartu', () async {
      final repository = _FakeRepository(acceptErrors: const ['ORDER_TAKEN']);
      final reporter = DriverLocationReporter(repository, _FakeLocation());
      final controller = build(repository, reporter);

      expect(await controller.accept(_offer()), isFalse);
      expect(repository.acceptCalls, 1);
      expect(controller.state.offers, isEmpty);
    });
  });

  group('offerAcceptOutcome', () {
    test('hanya kode posisi yang menandai percobaan ulang', () {
      expect(offerAcceptOutcome('DRIVER_POSITION_STALE').retryWithFreshPosition, isTrue);
      expect(offerAcceptOutcome('DRIVER_POSITION_UNKNOWN').retryWithFreshPosition, isTrue);

      for (final code in const [
        'ORDER_TAKEN',
        'ORDER_INVALID_STATUS',
        'NOT_FOUND',
        'ORDER_OUT_OF_RANGE',
        'DRIVER_NOT_ACTIVE',
      ]) {
        expect(
          offerAcceptOutcome(code).retryWithFreshPosition,
          isFalse,
          reason: code,
        );
      }
    });
  });
}
