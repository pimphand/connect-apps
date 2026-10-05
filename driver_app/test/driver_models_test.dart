import 'package:connect_driver/app/config/app_config.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pengujian model driver (§18 poin 11).
///
/// Yang diuji di sini adalah **toleransi parser**, bukan kebahagiaan jalur normal: setiap
/// field yang hilang atau berbentuk lain harus menghasilkan nilai aman, karena satu kartu
/// tawaran yang cacat tidak boleh menjatuhkan seluruh daftar atau membuat aplikasi gagal
/// membuka layar.
void main() {
  group('DriverProfile.fromJson', () {
    test('membaca DriverDTO apa adanya', () {
      final profile = DriverProfile.fromJson({
        'id': 'drv_1',
        'name': 'Budi',
        'phone': '081234567890',
        'vehicle_type': 'motor',
        'plate_number': 'D 1234 ABC',
        'status': 'active',
        'is_online': true,
        'last_seen_at': '2026-09-30T10:00:00.000Z',
        'created_at': '2026-01-05T00:00:00.000Z',
      });

      expect(profile.id, 'drv_1');
      expect(profile.name, 'Budi');
      expect(profile.status, DriverAccountStatus.active);
      expect(profile.isOnline, isTrue);
      expect(profile.canGoOnline, isTrue);
      expect(profile.plateNumber, 'D 1234 ABC');
      expect(profile.lastSeenAt, DateTime.utc(2026, 9, 30, 10));
      expect(profile.createdAt, DateTime.utc(2026, 1, 5));
    });

    test('status yang tidak dikenal dianggap menunggu verifikasi', () {
      final profile = DriverProfile.fromJson({'status': 'offline', 'is_online': false});

      expect(profile.status, DriverAccountStatus.pending);
      // Belum aktif ⇒ belum boleh Online, apa pun kata `is_online`.
      expect(profile.canGoOnline, isFalse);
    });

    test('field yang hilang memakai nilai aman, bukan melempar', () {
      final profile = DriverProfile.fromJson(const {});

      expect(profile.id, '');
      expect(profile.name, '');
      expect(profile.isOnline, isFalse);
      expect(profile.lastSeenAt, isNull);
    });

    test('copyWith hanya mengubah bidang yang diminta', () {
      final profile = DriverProfile.fromJson({'id': 'drv_1', 'name': 'Budi'});
      final updated = profile.copyWith(isOnline: true, status: DriverAccountStatus.active);

      expect(updated.id, 'drv_1');
      expect(updated.name, 'Budi');
      expect(updated.isOnline, isTrue);
      expect(updated.status, DriverAccountStatus.active);
    });
  });

  group('DriverDetail.fromJson', () {
    test('membaca profil, lokasi, dokumen, dan ringkasan sekaligus', () {
      final detail = DriverDetail.fromJson({
        'id': 'drv_1',
        'name': 'Budi',
        'status': 'active',
        'is_online': true,
        'location': {'lat': -6.9175, 'lng': 107.6191},
        'documents': [
          {'id': 'doc_1', 'kind': 'ktp', 'file_url': 'https://cdn.test/ktp.jpg', 'verified_at': '2026-01-06T00:00:00.000Z'},
          {'id': 'doc_2', 'kind': 'sim', 'file_url': 'https://cdn.test/sim.jpg', 'rejection_reason': 'Foto tidak terbaca'},
        ],
        'completed_orders': 42,
        'cancelled_orders': 3,
      });

      expect(detail.profile.id, 'drv_1');
      expect(detail.location?.lat, -6.9175);
      expect(detail.location?.lng, 107.6191);
      expect(detail.completedOrders, 42);
      expect(detail.cancelledOrders, 3);
      expect(detail.documents, hasLength(2));

      final ktp = detail.documents.first;
      expect(ktp.label, 'KTP');
      expect(ktp.verified, isTrue);

      final sim = detail.documents.last;
      expect(sim.label, 'SIM');
      expect(sim.verified, isFalse);
      expect(sim.rejectionReason, 'Foto tidak terbaca');
    });

    test('tanpa location/documents tetap terbaca', () {
      final detail = DriverDetail.fromJson({'id': 'drv_1'});

      expect(detail.location, isNull);
      expect(detail.documents, isEmpty);
      expect(detail.completedOrders, 0);
    });

    test('dokumen berjenis asing ditampilkan dengan kode huruf besar', () {
      final document = DriverDocument.fromJson({'kind': 'npwp'});

      expect(document.label, 'NPWP');
      expect(document.verified, isFalse);
    });
  });

  group('DriverOffer', () {
    Map<String, dynamic> offerJson({String serviceType = 'ojek'}) => {
      'id': 'ord_1',
      'code': 'ORD-1',
      'status': 'searching_driver',
      'service_type': serviceType,
      'customer': {'id': 'cus_1', 'name': 'Sari'},
      'pickup': {'address': 'Jl. Asia Afrika', 'lat': -6.921, 'lng': 107.61},
      'drop': {'address': 'Jl. Braga', 'lat': -6.917, 'lng': 107.609},
      'distance_meters': 4200,
      'total': 18000,
      'payment_method': 'cash',
      'distance_to_pickup_meters': 900,
      'created_at': '2026-09-30T10:00:00.000Z',
    };

    test('membaca snapshot DriverOfferDTO', () {
      final offer = DriverOffer.tryFromJson(offerJson());

      expect(offer, isNotNull);
      expect(offer!.id, 'ord_1');
      expect(offer.code, 'ORD-1');
      expect(offer.status, OrderStatus.searchingDriver);
      expect(offer.customerName, 'Sari');
      expect(offer.pickup.address, 'Jl. Asia Afrika');
      expect(offer.drop.address, 'Jl. Braga');
      expect(offer.distanceMeters, 4200);
      expect(offer.total, 18000);
      expect(offer.isCash, isTrue);
      expect(offer.distanceToPickupMeters, 900);
      expect(offer.isSupportedService, isTrue);
    });

    test('order mobil tetap terbaca (layanan didukung; server yang menyaring kendaraan)', () {
      final offer = DriverOffer.tryFromJson(offerJson(serviceType: 'car'));
      expect(offer, isNotNull);
      expect(offer!.isSupportedService, isTrue);
    });

    test('layanan tak dikenal dibuang di model', () {
      expect(DriverOffer.tryFromJson(offerJson(serviceType: 'pesawat')), isNull);
    });

    test('tanpa customer atau titik jemput tetap terbaca', () {
      final offer = DriverOffer.tryFromJson({
        'id': 'ord_2',
        'code': 'ORD-2',
        'service_type': 'motor',
        'total': 12000,
        'payment_method': 'connectpay',
      })!;

      expect(offer.customerName, isNull);
      expect(offer.pickup.address, '');
      expect(offer.distanceToPickupMeters, isNull);
      expect(offer.isCash, isFalse);
    });

    test('membaca payload kanal feed order.available', () {
      final offer = DriverOffer.fromChannelJson({
        'order_id': 'ord_3',
        'code': 'ORD-3',
        'status': 'pending',
        'service_type': 'ojek',
        'customer_name': 'Rina',
        'pickup': {'address': 'Jl. Merdeka', 'lat': -6.9, 'lng': 107.6},
        'drop': {'address': 'Jl. Dago', 'lat': -6.88, 'lng': 107.62},
        'distance_meters': 3000,
        'total': 15000,
        'payment_method': 'cash',
        'distance_to_pickup_meters': 500,
        'created_at': '2026-09-30T10:00:00.000Z',
      });

      // `order_id` di payload kanal, bukan `id`.
      expect(offer.id, 'ord_3');
      expect(offer.customerName, 'Rina');
      expect(offer.isSupportedService, isTrue);
    });
  });

  group('DriverAuthSession.fromJson', () {
    test('membaca driver bersarang + token', () {
      final session = DriverAuthSession.fromJson({
        'driver': {'id': 'drv_1', 'name': 'Budi', 'status': 'active'},
        'access_token': 'access',
        'refresh_token': 'refresh',
        'expires_in': 900,
      });

      expect(session.driver.id, 'drv_1');
      expect(session.accessToken, 'access');
      expect(session.refreshToken, 'refresh');
      expect(session.expiresIn, 900);
    });

    test('bentuk datar (driver sejajar token) tetap terbaca', () {
      final session = DriverAuthSession.fromJson({
        'id': 'drv_2',
        'access_token': 'access',
        'refresh_token': 'refresh',
      });

      expect(session.driver.id, 'drv_2');
    });

    test('expires_in hilang memakai bawaan 900 detik', () {
      expect(DriverAuthSession.fromJson(const {}).expiresIn, 900);
    });
  });

  group('helper status', () {
    test('label status order satu sumber', () {
      expect(orderStatusLabel(OrderStatus.driverArriving), 'Driver menuju lokasi');
      expect(orderStatusLabel(OrderStatus.tripStarted), 'Dalam perjalanan');
      expect(orderStatusLabel(OrderStatus.cancelled), 'Dibatalkan');
    });

    test('hanya status berjalan yang dianggap order aktif', () {
      expect(isActiveOrderStatus(OrderStatus.driverAssigned), isTrue);
      expect(isActiveOrderStatus(OrderStatus.tripStarted), isTrue);
      expect(isActiveOrderStatus(OrderStatus.completed), isFalse);
      expect(isActiveOrderStatus(OrderStatus.pending), isFalse);
    });

    test('label status akun', () {
      expect(driverAccountStatusFromWire('active'), DriverAccountStatus.active);
      expect(driverAccountStatusFromWire('suspended'), DriverAccountStatus.suspended);
      expect(driverAccountStatusFromWire('apa pun'), DriverAccountStatus.pending);
      expect(driverAccountStatusLabel(DriverAccountStatus.suspended), 'Ditangguhkan');
    });

    test('parseIsoDate menolak nilai yang bukan tanggal', () {
      expect(parseIsoDate('bukan tanggal'), isNull);
      expect(parseIsoDate(null), isNull);
      expect(parseIsoDate(1234), isNull);
    });
  });

  group('foto profil', () {
    test('photo_url dibaca; kosong atau hilang berarti belum diunggah', () {
      expect(
        DriverProfile.fromJson({'photo_url': 'https://cdn.test/a.webp'}).photoUrl,
        'https://cdn.test/a.webp',
      );
      expect(DriverProfile.fromJson({'photo_url': ''}).photoUrl, isNull);
      expect(DriverProfile.fromJson(const {}).photoUrl, isNull);
    });

    test('copyWith mengubah foto, dan string kosong menghapusnya', () {
      final profile = DriverProfile.fromJson({
        'id': 'drv_1',
        'photo_url': 'https://cdn.test/a.webp',
      });

      // photoUrl null (default) = tidak diubah.
      expect(profile.copyWith(isOnline: true).photoUrl, 'https://cdn.test/a.webp');
      expect(
        profile.copyWith(photoUrl: 'https://cdn.test/b.webp').photoUrl,
        'https://cdn.test/b.webp',
      );
      // String kosong adalah satu-satunya cara menghapus foto lewat copyWith.
      expect(profile.copyWith(photoUrl: '').photoUrl, isNull);
    });
  });

  group('AppConfig.absoluteUrl', () {
    test('URL absolut diteruskan apa adanya', () {
      expect(
        AppConfig.absoluteUrl('https://cdn.test/a.webp'),
        'https://cdn.test/a.webp',
      );
    });

    test('jalur relatif ditempelkan ke basis API', () {
      expect(
        AppConfig.absoluteUrl('/api/v1/driver/me/photo?v=a'),
        '${AppConfig.apiBaseUrl}/api/v1/driver/me/photo?v=a',
      );
    });
  });
}
