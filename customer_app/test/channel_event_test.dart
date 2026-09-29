// Kontrak kanal realtime (`docs/realtime_channel.md`): payload JSON harus
// diterjemahkan menjadi event bertipe, dan tipe yang tidak dikenal diabaikan
// (bukan crash) supaya versi klien lama tetap jalan.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:connect/core/models/api_models.dart';
import 'package:connect/core/models/models.dart';
import 'package:connect/core/realtime/realtime_service.dart';
import 'package:connect/core/utils/formatters.dart';

void main() {
  group('parseChannelPayload', () {
    test('ready membawa versi protokol dan heartbeat', () {
      final event = parseChannelPayload(
        jsonEncode({
          'type': 'ready',
          'protocol_version': 1,
          'order_id': 'o-1',
          'role': 'customer',
          'heartbeat_seconds': 30,
          'at': '2026-09-29T02:00:00.000Z',
        }),
      );

      expect(event, isA<ChannelReadyEvent>());
      final ready = event! as ChannelReadyEvent;
      expect(ready.protocolVersion, 1);
      expect(ready.role, 'customer');
      expect(ready.heartbeatSeconds, 30);
      expect(ready.orderId, 'o-1');
    });

    test('order.status memetakan status kabel ke enum', () {
      final event =
          parseChannelPayload(
                jsonEncode({
                  'type': 'order.status',
                  'order_id': 'o-1',
                  'status': 'driver_assigned',
                  'at': '2026-09-29T02:00:00.000Z',
                }),
              )!
              as ChannelOrderStatusEvent;

      expect(event.status, OrderStatus.driverAssigned);
    });

    test('driver.location membawa posisi, rute ringkas, dan progres', () {
      final event =
          parseChannelPayload(
                jsonEncode({
                  'type': 'driver.location',
                  'order_id': 'o-1',
                  'status': 'driver_arriving',
                  'driver_location': {
                    'lat': -6.9180,
                    'lng': 107.6200,
                    'updated_at': '2026-09-29T02:00:05.000Z',
                  },
                  'route': {
                    'leg': 'pickup',
                    'label': 'Menuju titik jemput',
                    'provider': 'osm',
                    'origin': {'lat': -6.9175, 'lng': 107.6191},
                    'destination': {'lat': -6.9271, 'lng': 107.6330},
                    'distance_meters': 2400,
                    'duration_seconds': 480,
                    'computed_at': '2026-09-29T02:00:00.000Z',
                    'cached': false,
                  },
                  'progress': {
                    'index': 3,
                    'snapped': {'lat': -6.9180, 'lng': 107.6200},
                    'traveled_meters': 400,
                    'remaining_meters': 2000,
                    'ratio': 0.16,
                    'bearing_degrees': 42,
                    'eta_seconds': 360,
                  },
                  'at': '2026-09-29T02:00:05.000Z',
                }),
              )!
              as ChannelDriverLocationEvent;

      expect(event.status, OrderStatus.driverArriving);
      expect(event.driverLocation?.lat, closeTo(-6.9180, 0.0001));
      expect(event.route?.leg, RouteLeg.pickup);
      // Ringkasan kanal tidak membawa titik; geometri tetap milik snapshot `track`.
      expect(event.route?.polyline, isEmpty);
      expect(event.progress?.bearingDegrees, closeTo(42, 0.01));
      expect(event.progress?.etaSeconds, 360);
    });

    test('pong dan error dikenali', () {
      expect(
        parseChannelPayload(jsonEncode({'type': 'pong', 'order_id': 'o-1', 'at': 'x'})),
        isA<ChannelPongEvent>(),
      );

      final error =
          parseChannelPayload(
                jsonEncode({'type': 'error', 'order_id': 'o-1', 'code': 'UNKNOWN_MESSAGE'})
              )!
              as ChannelErrorEvent;
      expect(error.code, 'UNKNOWN_MESSAGE');
    });

    test('tipe tidak dikenal dan payload rusak diabaikan', () {
      expect(parseChannelPayload(jsonEncode({'type': 'future.event', 'order_id': 'o-1'})), isNull);
      expect(parseChannelPayload('bukan json'), isNull);
      expect(parseChannelPayload(42), isNull);
    });
  });

  group('formatters', () {
    test('formatRupiah memakai pemisah ribuan', () {
      expect(formatRupiah(12500), 'Rp 12.500');
      expect(formatRupiah(0), 'Rp 0');
    });

    test('formatDistance beralih ke km di atas 1000 m', () {
      expect(formatDistance(820), '820 m');
      expect(formatDistance(3668), '3,7 km');
    });

    test('formatEta memilih satuan yang masuk akal', () {
      expect(formatEta(45), '45 detik');
      expect(formatEta(108), '2 menit');
      expect(formatEta(4200), '1 jam 10 menit');
      expect(formatEta(0), 'Tiba');
    });
  });
}
