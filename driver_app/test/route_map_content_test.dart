// Aturan isi peta driver: order aktif mengalahkan pratinjau tawaran, perjalanan yang sudah
// berakhir tidak menyisakan apa pun, dan tawaran yang kartunya sudah hilang tidak boleh
// meninggalkan garisnya. Murni — diuji tanpa menggambar peta.

import 'package:flutter_test/flutter_test.dart';

import 'package:connect_driver/core/models/api_models.dart';
import 'package:connect_driver/core/models/driver_models.dart';
import 'package:connect_driver/core/models/models.dart';
import 'package:connect_driver/features/active_order/data/active_order_data.dart';
import 'package:connect_driver/features/active_order/data/route_map_content.dart';
import 'package:connect_driver/features/offers/data/offer_route_preview.dart';

void main() {
  const pickup = ApiLocation(address: 'Jl. Asia Afrika', lat: -6.92, lng: 107.61);
  const drop = ApiLocation(address: 'Jl. Braga', lat: -6.91, lng: 107.60);

  const activeRoute = [
    ApiRoutePoint(lat: -6.95, lng: 107.65),
    ApiRoutePoint(lat: -6.92, lng: 107.61),
  ];

  const previewRoute = [
    ApiRoutePoint(lat: -6.92, lng: 107.61),
    ApiRoutePoint(lat: -6.91, lng: 107.60),
  ];

  ApiOrder orderWith(OrderStatus status) => ApiOrder(
    id: 'ord_1',
    code: 'ORD-1',
    status: status,
    serviceType: 'ojek',
    pickup: pickup,
    drop: drop,
  );

  DriverOffer offerInList() => const DriverOffer(
    id: 'ord_2',
    code: 'ORD-2',
    status: OrderStatus.searchingDriver,
    serviceType: 'ojek',
    pickup: pickup,
    drop: drop,
    distanceMeters: 3000,
    total: 15000,
    paymentMethod: 'cash',
  );

  const readyPreview = OfferRoutePreview(
    status: OfferRoutePreviewStatus.ready,
    polyline: previewRoute,
  );

  const snapped = ApiRoutePoint(lat: -6.95, lng: 107.65);

  group('order aktif', () {
    test('rute order dipakai dan pratinjau tawaran diabaikan', () {
      final content = routeMapContent(
        activeOrder: ActiveOrderState(
          order: orderWith(OrderStatus.driverAssigned),
          polyline: activeRoute,
          progress: const ApiRouteProgress(snapped: snapped),
        ),
        previewOffer: offerInList(),
        preview: readyPreview,
      );

      expect(content.pickup, pickup);
      expect(content.destination, drop);
      expect(content.route, activeRoute);
      expect(content.vehicle, snapped);
      expect(content.hasContent, isTrue);
    });

    test('perjalanan yang selesai tidak meninggalkan rute maupun ikon motor', () {
      final content = routeMapContent(
        activeOrder: ActiveOrderState(
          order: orderWith(OrderStatus.completed),
          polyline: activeRoute,
          progress: const ApiRouteProgress(snapped: snapped),
        ),
        previewOffer: null,
        preview: null,
      );

      expect(content.pickup, isNull);
      expect(content.destination, isNull);
      expect(content.route, isEmpty);
      expect(content.vehicle, isNull);
      expect(content.hasContent, isFalse);
    });

    test('order yang dibatalkan juga tidak menyisakan peta terakhir', () {
      final content = routeMapContent(
        activeOrder: ActiveOrderState(
          order: orderWith(OrderStatus.cancelled),
          polyline: activeRoute,
        ),
        previewOffer: null,
        preview: null,
      );

      expect(content.hasContent, isFalse);
    });

    test('order aktif yang belum terbaca tidak jatuh kembali ke pratinjau', () {
      final content = routeMapContent(
        activeOrder: const ActiveOrderState(),
        previewOffer: offerInList(),
        preview: readyPreview,
      );

      expect(content.route, isEmpty);
      expect(content.hasContent, isFalse);
    });
  });

  group('pratinjau tawaran', () {
    test('dipakai selama kartunya masih ada', () {
      final content = routeMapContent(
        activeOrder: null,
        previewOffer: offerInList(),
        preview: readyPreview,
      );

      expect(content.pickup, pickup);
      expect(content.destination, drop);
      expect(content.route, previewRoute);
      expect(content.hasContent, isTrue);
    });

    test('tawaran yang sudah hilang tidak meninggalkan garisnya', () {
      final content = routeMapContent(
        activeOrder: null,
        previewOffer: null,
        preview: readyPreview,
      );

      expect(content.pickup, isNull);
      expect(content.route, isEmpty);
      expect(content.hasContent, isFalse);
    });

    test('tanpa order dan tanpa tawaran, peta hanya menandai posisi driver', () {
      final content = routeMapContent(activeOrder: null, previewOffer: null, preview: null);

      expect(content.hasContent, isFalse);
    });
  });
}
