// Memastikan model klien cocok dengan kontrak `/api/v1` yang dikirim worker.
//
// Contoh JSON di bawah disalin dari respons nyata yang didokumentasikan di
// `docs/flutter_customer_app_prompt.md` §16.1 dan `docs/realtime_channel.md`.
// Kalau server mengganti nama field, test ini gagal lebih dulu daripada aplikasi.

import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';

void main() {
  group('OrderStatus ↔ kabel', () {
    test('memetakan seluruh status dua arah', () {
      for (final status in OrderStatus.values) {
        expect(orderStatusFromWire(orderStatusToWire(status)), status);
      }
    });

    test('snake_case dari server dikenali', () {
      expect(orderStatusFromWire('searching_driver'), OrderStatus.searchingDriver);
      expect(orderStatusFromWire('driver_arrived'), OrderStatus.driverArrived);
      expect(orderStatusFromWire('trip_started'), OrderStatus.tripStarted);
    });
  });

  group('ApiOrderTracking.fromJson', () {
    final json = {
      'order_id': '9f1d3c2e-0000-4000-8000-000000000001',
      'status': 'driver_arriving',
      'driver': {
        'id': '9f1d3c2e-0000-4000-8000-000000000002',
        'name': 'Budi Santoso',
        'phone': '081298765401',
        'vehicle_type': 'motor',
        'plate_number': 'D 1234 ABC',
        'status': 'busy',
        'is_online': true,
      },
      'driver_location': {
        'lat': -8.5989,
        'lng': 116.1498,
        'updated_at': '2026-09-29T02:11:00.000Z',
      },
      'route': {
        'order_id': '9f1d3c2e-0000-4000-8000-000000000001',
        'status': 'driver_arriving',
        'leg': 'pickup',
        'label': 'Menuju titik jemput',
        'provider': 'osm',
        'origin': {'lat': -8.6000, 'lng': 116.1400},
        'destination': {'lat': -8.5989, 'lng': 116.1498},
        'distance_meters': 1712,
        'duration_seconds': 233,
        'computed_at': '2026-09-29T02:10:30.000Z',
        'cached': true,
        'points': [
          {'lat': -8.6000, 'lng': 116.1400},
          {'lat': -8.5995, 'lng': 116.1450},
          {'lat': -8.5989, 'lng': 116.1498},
        ],
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [116.1400, -8.6000],
            [116.1450, -8.5995],
            [116.1498, -8.5989],
          ],
        },
      },
      'progress': {
        'index': 1,
        'snapped': {'lat': -8.5995, 'lng': 116.1450},
        'traveled_meters': 916,
        'remaining_meters': 796,
        'ratio': 0.535,
        'bearing_degrees': 93,
        'eta_seconds': 108,
      },
      'channel': {
        'path': '/api/v1/orders/9f1d3c2e-0000-4000-8000-000000000001/channel',
        'ticket_path': '/api/v1/orders/9f1d3c2e-0000-4000-8000-000000000001/channel-ticket',
        'ticket_query_param': 'ticket',
        'ticket_header': 'x-channel-ticket',
        'protocol_version': 1,
        'heartbeat_seconds': 30,
      },
      'next_poll_seconds': 5,
    };

    test('membaca status, driver, posisi, dan progres', () {
      final tracking = ApiOrderTracking.fromJson(json);

      expect(tracking.status, OrderStatus.driverArriving);
      expect(tracking.driver?.name, 'Budi Santoso');
      expect(tracking.driver?.vehicleType, 'motor');
      expect(tracking.driverLocation?.lat, closeTo(-8.5989, 0.0001));
      expect(tracking.nextPollSeconds, 5);
      expect(tracking.channel?.heartbeatSeconds, 30);

      final progress = tracking.progress!;
      expect(progress.bearingDegrees, closeTo(93, 0.01));
      expect(progress.remainingMeters, 796);
      expect(progress.snapped.lng, closeTo(116.1450, 0.0001));
    });

    test('geometri GeoJSON [lng, lat] dibalik menjadi titik [lat, lng]', () {
      final route = ApiOrderTracking.fromJson(json).route!;

      expect(route.leg, RouteLeg.pickup);
      expect(route.provider, RouteProvider.osm);
      expect(route.polyline.length, 3);
      expect(route.polyline.first.lat, closeTo(-8.6000, 0.0001));
      expect(route.polyline.first.lng, closeTo(116.1400, 0.0001));
      expect(route.geometry?.points.last.lat, closeTo(-8.5989, 0.0001));
    });

    test('route tanpa geometri (include_route=false) tetap valid', () {
      final withoutPoints = Map<String, dynamic>.from(json);
      withoutPoints['route'] = {
        ...(json['route']! as Map<String, dynamic>),
        'points': null,
        'geometry': null,
      };

      final route = ApiOrderTracking.fromJson(withoutPoints).route!;
      expect(route.polyline, isEmpty);
      expect(route.distanceMeters, 1712);
    });
  });

  group('ApiOrder.fromJson', () {
    test('membaca order lengkap termasuk linimasa dan izin batal', () {
      final order = ApiOrder.fromJson({
        'id': '9f1d3c2e-0000-4000-8000-000000000003',
        'code': 'ORD-2026-0005',
        'status': 'trip_started',
        'service_type': 'ojek',
        'customer': {'id': 'u-1', 'name': 'Ayu', 'phone': '08123'},
        'driver': null,
        'pickup': {'address': 'RS Agung', 'lat': -6.9175, 'lng': 107.6191},
        'drop': {'address': 'Gedung Prima', 'lat': -6.9271, 'lng': 107.6330},
        'distance_meters': 2400,
        'fare': 11000,
        'discount': 3000,
        'total': 9000,
        'voucher_code': 'HEMAT3K',
        'payment_method': 'connectpay',
        'cancel': null,
        'allowed_next_statuses': ['completed'],
        'can_cancel': false,
        'created_at': '2026-09-29T02:00:00.000Z',
        'updated_at': '2026-09-29T02:20:00.000Z',
        'timeline': [
          {
            'id': 'e-1',
            'from_status': 'driver_arrived',
            'to_status': 'trip_started',
            'actor_type': 'driver',
            'actor_id': 'd-1',
            'actor_name': 'Budi',
            'note': null,
            'created_at': '2026-09-29T02:20:00.000Z',
          },
        ],
      });

      expect(order.code, 'ORD-2026-0005');
      expect(order.status, OrderStatus.tripStarted);
      expect(order.canCancel, isFalse);
      expect(order.allowedNextStatuses, [OrderStatus.completed]);
      expect(order.voucherCode, 'HEMAT3K');
      expect(order.timeline.single.fromStatus, OrderStatus.driverArrived);
      expect(order.timeline.single.toStatus, OrderStatus.tripStarted);
    });
  });

  group('voucher & tarif', () {
    test('ApiVoucher membaca nilai diskon hasil perhitungan server', () {
      final voucher = ApiVoucher.fromJson({
        'id': 'v-1',
        'code': 'BARU5K',
        'description': 'Diskon Rp 5.000 untuk pengguna baru',
        'type': 'fixed',
        'value': 5000,
        'max_discount': null,
        'min_fare': 15000,
        'quota': 100,
        'used_count': 4,
        'starts_at': '2026-08-01T00:00:00.000Z',
        'ends_at': '2026-12-31T00:00:00.000Z',
        'is_active': true,
        'discount': 5000,
      });

      expect(voucher.code, 'BARU5K');
      expect(voucher.minFare, 15000);
      expect(voucher.discount, 5000);
    });

    test('ApiFareEstimate membaca rincian tarif', () {
      final estimate = ApiFareEstimate.fromJson({
        'base_fare': 5000,
        'distance_fare': 6000,
        'subtotal': 11000,
        'platform_fee': 1000,
        'discount': 0,
        'total': 12000,
        'service_type': 'ojek',
        'distance_meters': 2400,
        'currency': 'IDR',
        'voucher_code': null,
      });

      expect(estimate.total, 12000);
      expect(estimate.platformFee, 1000);
      expect(estimate.currency, 'IDR');
    });
  });
}
