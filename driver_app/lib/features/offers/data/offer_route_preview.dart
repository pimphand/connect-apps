import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/repositories/driver_repository.dart';

/// Keadaan pratinjau rute penumpang untuk satu kartu tawaran.
enum OfferRoutePreviewStatus { loading, ready, unavailable }

class OfferRoutePreview {
  const OfferRoutePreview({
    required this.status,
    this.route,
    this.polyline = const [],
    this.message,
  });

  final OfferRoutePreviewStatus status;

  /// Ringkasan rute dari server (jarak, durasi, label) — bukan hasil hitungan klien.
  final ApiRoute? route;

  /// Geometri untuk digambar di peta; dipertahankan setelah snapshot berikutnya.
  final List<ApiRoutePoint> polyline;

  /// Alasan tidak tersedia (`ROUTE_UNAVAILABLE`, dst.) bila statusnya bukan `ready`.
  final String? message;
}

/// Pratinjau rute penumpang **per kartu tawaran** (§10.3): geometri leg `trip`
/// (titik jemput → tujuan) diambil dari `GET /orders/{id}/route?leg=trip`.
///
/// Kenapa sesi cache dan bukan `FutureProvider.family` biasa: rutenya diambil **sekali per
/// kartu**, kemudian dipakai lagi setiap kali driver membuka-tutup pratinjaunya. Kalau
/// diambil ulang tiap ketukan, geometri rute (puluhan kilo-charakter polyline) akan diunduh
/// berkali-kali hanya untuk melihat gambar yang sama — persis pola yang dilarang §5.3.
///
/// Isi cache dibuang bersama provider ini (autoDispose), dan karena beranda yang memegangnya
/// selama layar itu hidup, umur cache = umur layar beranda.
class OfferRoutePreviewController extends StateNotifier<Map<String, OfferRoutePreview>> {
  OfferRoutePreviewController(this._repository) : super(const {});

  final DriverRepository _repository;

  /// Mengambil rute satu order; panggilan berulang untuk order yang sama tidak melakukan
  /// permintaan baru (baik yang sedang berjalan maupun yang sudah tersimpan).
  Future<void> load(String orderId) async {
    if (state.containsKey(orderId)) return;

    state = {...state, orderId: const OfferRoutePreview(status: OfferRoutePreviewStatus.loading)};

    try {
      final result = await _repository.getOrderRoute(
        orderId,
        leg: RouteLeg.trip,
        includeRoute: true,
      );
      if (!mounted) return;

      state = {
        ...state,
        orderId: OfferRoutePreview(
          status: OfferRoutePreviewStatus.ready,
          route: result.route,
          polyline: result.route.polyline,
        ),
      };
    } on ApiException catch (error) {
      if (!mounted) return;

      // Order yang baru masuk sering belum bisa dirutekan (geometri trip baru dihitung saat
      // ada yang menanyakan). Itu bukan kegagalan yang perlu menakutkan driver: kartunya
      // tetap menampilkan titik jemput/tujuan apa adanya dari payload tawaran.
      state = {
        ...state,
        orderId: OfferRoutePreview(
          status: OfferRoutePreviewStatus.unavailable,
          message: error.message,
        ),
      };
    }
  }
}

final offerRoutePreviewProvider =
    StateNotifierProvider.autoDispose<OfferRoutePreviewController, Map<String, OfferRoutePreview>>(
      (ref) => OfferRoutePreviewController(ref.watch(driverRepositoryProvider)),
    );

/// Order yang pratinjau rutenya sedang ditampilkan di peta beranda; `null` = tidak ada.
final offerRoutePreviewOrderProvider = StateProvider.autoDispose<String?>((ref) => null);
