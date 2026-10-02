import '../../../core/models/api_models.dart';
import '../../../core/models/driver_models.dart';
import '../../offers/data/offer_route_preview.dart';
import 'active_order_data.dart';

/// Isi yang digambar peta driver — dipakai beranda **dan** layar order aktif supaya aturan
/// "apa yang boleh tertinggal di peta" hanya ada di satu tempat.
class RouteMapContent {
  const RouteMapContent({
    this.pickup,
    this.destination,
    this.route = const [],
    this.vehicle,
    this.vehicleBearing = 0,
  });

  /// Titik jemput order; `null` = tidak ada yang digambar.
  final ApiLocation? pickup;
  final ApiLocation? destination;

  /// Geometri rute; kosong = tidak ada garis.
  final List<ApiRoutePoint> route;

  /// Posisi ikon motor (posisi driver yang sudah menempel ke rute).
  final ApiRoutePoint? vehicle;
  final double vehicleBearing;

  /// Ada sesuatu untuk digambar; `false` = peta hanya menandai posisi driver.
  bool get hasContent =>
      pickup != null || destination != null || route.isNotEmpty || vehicle != null;
}

/// Menentukan isi peta driver: **order aktif mengalahkan pratinjau tawaran**.
///
/// Peta beranda dulu hanya mengenal pratinjau tawaran, yang isinya baru terisi kalau driver
/// menekan "Lihat rute". Begitu order di-ACC, `previewOffer` karena itu `null` — dan pada kasus
/// yang paling penting, driver yang ACC cepat tanpa sempat mempratinjau, peta kembali kosong:
/// tanpa titik jemput, tanpa tujuan, tanpa garis, walau ordernya sudah jadi milik driver.
/// Order aktif membawa geometrinya sendiri (`ActiveOrderController` mengambilnya dengan
/// `includeRoute: true`), jadi itulah yang dipakai selama order berjalan.
RouteMapContent routeMapContent({
  required ActiveOrderState? activeOrder,
  required DriverOffer? previewOffer,
  required OfferRoutePreview? preview,
}) {
  final active = activeOrder;
  if (active != null) {
    // Perjalanan yang sudah berakhir tidak menyisakan apa pun: garis terakhir dan ikon motor
    // yang berhenti di titik terakhir itulah yang tampak "nyangkut" di peta setelah driver
    // menekan Selesaikan. Peta kembali hanya menandai posisi driver saat ini.
    if (active.isFinished) return const RouteMapContent();

    return RouteMapContent(
      pickup: active.order?.pickup,
      destination: active.order?.drop,
      route: active.polyline,
      vehicle: active.vehicle,
      vehicleBearing: active.bearing,
    );
  }

  // Pratinjau hanya berlaku selama kartu tawarannya masih ada. Tawaran yang diambil driver lain
  // atau kedaluwarsa tidak boleh meninggalkan garisnya — kalau tidak, rute order yang sudah
  // hilang tetap tertinggal di peta beranda.
  final offer = previewOffer;
  if (offer == null) return const RouteMapContent();

  return RouteMapContent(
    pickup: offer.pickup,
    destination: offer.drop,
    route: preview?.polyline ?? const [],
  );
}
