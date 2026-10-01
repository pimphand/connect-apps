import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/api_models.dart';
import '../theme/app_theme.dart';
import 'map_markers.dart';

/// Titik tengah netral saat aplikasi benar-benar belum tahu posisi pengguna.
///
/// Sengaja **bukan** kota tertentu: dulu peta dipaku ke koordinat Bandung, sehingga
/// pengguna di Yogyakarta melihat peta Kota Bandung seolah itu posisinya. Lebih baik
/// menampilkan Indonesia pada zoom negara daripada berbohong soal lokasi.
const LatLng kUnknownLocationCenter = LatLng(-2.5489, 118.0149);

/// Zoom negara yang dipakai bersama [kUnknownLocationCenter].
const double kUnknownLocationZoom = 5;

/// Peta rute berbasis **Leaflet** (port Dart: `flutter_map`) dengan tile OpenStreetMap.
///
/// Dipakai bersama oleh beranda (peta + pratinjau tawaran) dan layar order aktif. Alasan
/// memakai Leaflet/OSM, bukan SDK peta berbayar:
///
/// - tidak perlu API key, jadi app bisa jalan di semua target (Android/iOS/Web);
/// - sumber geometri rute sama dengan backend (OSM), sehingga garis di peta
///   penumpang dan driver identik.
///
/// Garis rute **tidak** dihitung di sini: pemanggil mengisi [route] dari server
/// (`route.polyline`) atau dari pratinjau OSRM.
class RideMap extends StatefulWidget {
  const RideMap({
    super.key,
    this.pickup,
    this.destination,
    this.route = const [],
    this.vehicle,
    this.vehicleBearing = 0,
    this.vehicleAnimation = const Duration(milliseconds: 1200),
    this.showVehiclePulse = false,
    this.onTap,
    this.onMapReady,
    this.mapController,
    this.interactive = true,
    this.autoFit = true,
    this.followVehicle = false,
    this.followZoom = 16,
    this.initialZoom = 15,
    this.routeColor = AppColors.primaryDark,
    this.fitPadding = const EdgeInsets.fromLTRB(56, 140, 56, 300),
    this.currentLocation,
    this.fallbackCenter,
  });

  final ApiLocation? pickup;
  final ApiLocation? destination;

  /// Geometri rute (`[lat, lng]` berurutan) yang sudah dihitung server.
  final List<ApiRoutePoint> route;

  /// Posisi ikon motor — sebaiknya `progress.snapped` dari server, bukan posisi mentah.
  final ApiRoutePoint? vehicle;

  /// Rotasi ikon motor (derajat, 0 = utara) dari `progress.bearing_degrees`.
  final double vehicleBearing;

  /// Durasi interpolasi saat posisi motor berubah, supaya gerakannya tidak melompat.
  final Duration vehicleAnimation;
  final bool showVehiclePulse;
  final void Function(LatLng point)? onTap;

  /// Dipanggil setelah peta siap; berguna untuk menyimpan controller dari luar.
  final void Function(MapController controller)? onMapReady;
  final MapController? mapController;
  final bool interactive;

  /// Sesuaikan kamera otomatis saat rute/titik berubah.
  final bool autoFit;

  /// Pusatkan kamera ke ikon motor setiap posisinya berubah.
  ///
  /// Dibutuhkan saat **pengantaran**: geometri leg `trip` dibekukan dari titik jemput
  /// (`warmOrderRoute`), jadi tanda tangan konten tidak pernah berubah lagi — [autoFit]
  /// berhenti menyentuh kamera dan motor pelan-pelan berjalan keluar layar. Dengan mode
  /// ini justru petanya yang mengikuti motor.
  final bool followVehicle;

  /// Zoom yang dipakai saat [followVehicle] aktif.
  final double followZoom;

  final double initialZoom;
  final Color routeColor;
  final EdgeInsets fitPadding;

  /// Posisi perangkat saat ini (`LatLng`). Dipakai sebagai pusat peta saat belum ada
  /// rute/titik lain, dan digambar sebagai titik "Anda di sini" selama titik jemput
  /// belum ditetapkan. Null = posisi belum diketahui (izin ditolak / GPS mati).
  final LatLng? currentLocation;

  /// Pusat peta cadangan terakhir. Null = tidak ada kota yang dipatok; peta memakai
  /// [kUnknownLocationCenter] pada zoom negara (lihat [kUnknownLocationZoom]).
  final LatLng? fallbackCenter;

  @override
  State<RideMap> createState() => RideMapState();
}

class RideMapState extends State<RideMap> with SingleTickerProviderStateMixin {
  late final MapController _controller =
      widget.mapController ?? MapController();
  late final AnimationController _vehicle = AnimationController(
    vsync: this,
    duration: widget.vehicleAnimation,
  );
  ApiRoutePoint? _from;
  ApiRoutePoint? _to;
  double _fromBearing = 0;
  double _toBearing = 0;
  ApiRoutePoint? _snapshot;

  @override
  void initState() {
    super.initState();
    _to = widget.vehicle;
    _snapshot = widget.vehicle;
    _toBearing = widget.vehicleBearing;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onMapReady?.call(_controller);

      if (widget.followVehicle && _to != null) {
        centerOnVehicle();
        return;
      }

      if (widget.autoFit) fitToContent(animate: false);
    });
  }

  @override
  void didUpdateWidget(RideMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.vehicleAnimation != oldWidget.vehicleAnimation) {
      _vehicle.duration = widget.vehicleAnimation;
    }

    final target = widget.vehicle;
    final moved = target != null && !_samePoint(target, _to);

    if (moved) {
      // Mulai interpolasi dari posisi yang sedang tampil, bukan dari data lama.
      _from = _snapshot ?? _to ?? target;
      _to = target;
      _fromBearing = _toBearing;
      _toBearing = widget.vehicleBearing;
      _vehicle.forward(from: 0).whenComplete(() {
        // Posisi berikutnya bisa datang sebelum animasi ini selesai (mis. laporan
        // terakhir sebelum driver tiba, lalu laporan "tiba" sesaat setelahnya). Animasi
        // lama yang dibatalkan juga memanggil `whenComplete`, dan kalau ia membersihkan
        // `_from` milik animasi yang **sedang** berjalan, ikon akan melompat ke titik
        // baru alih-alih bergerak. Nilai < 1 berarti animasi ini sudah digantikan.
        if (_vehicle.value < 1) return;

        _snapshot = _to;
        _from = null;
      });
    } else if (target != null &&
        widget.vehicleBearing != oldWidget.vehicleBearing) {
      _fromBearing = _toBearing;
      _toBearing = widget.vehicleBearing;
      _vehicle.forward(from: 0);
    }

    if (!widget.autoFit) return;

    // Mode ikuti motor: kamera hanya digerakkan posisi motor. Saat mode ini baru
    // dimatikan (leg berganti, mis. pengantaran selesai) rute baru tetap perlu dipasang.
    final followChanged = widget.followVehicle != oldWidget.followVehicle;
    if (widget.followVehicle) {
      if (moved || followChanged) centerOnVehicle();
      return;
    }

    final contentChanged =
        _contentSignature(widget) != _contentSignature(oldWidget);
    final locationChanged =
        !_sameLatLng(widget.currentLocation, oldWidget.currentLocation);

    if (followChanged || contentChanged) {
      fitToContent();
      return;
    }

    // Tanpa konten (belum ada rute/titik), peta harus mengikuti posisi perangkat.
    // Inilah kenapa sebelumnya peta "tidak di lokasi saya": GPS baru tiba beberapa
    // saat SETELAH peta dibangun, dan kedatangan itu tidak pernah menggerakkan kamera
    // sehingga peta tertahan di tampilan netral (zoom negara). Kalau sudah ada konten
    // (rute/titik jemput), perubahan posisi tidak menggeser kamera supaya peta tidak
    // melawan driver yang sedang membaca rute.
    if (locationChanged && !_hasContent) fitToContent();
  }

  @override
  void dispose() {
    _vehicle.dispose();
    super.dispose();
  }

  static bool _samePoint(ApiRoutePoint a, ApiRoutePoint? b) =>
      b != null && a.lat == b.lat && a.lng == b.lng;

  static bool _sameLatLng(LatLng? a, LatLng? b) {
    if (a == null || b == null) return a == b;
    return a.latitude == b.latitude && a.longitude == b.longitude;
  }

  /// Apakah peta punya sesuatu untuk dibingkai (rute atau titik jemput/tujuan)?
  bool get _hasContent => _contentCoordinates().isNotEmpty;

  static String _contentSignature(RideMap map) {
    final pickup = map.pickup;
    final destination = map.destination;
    final first = map.route.isEmpty ? null : map.route.first;
    final last = map.route.isEmpty ? null : map.route.last;
    return '${pickup?.lat},${pickup?.lng}|${destination?.lat},${destination?.lng}'
        '|${map.route.length}|${first?.lat},${first?.lng}|${last?.lat},${last?.lng}';
  }

  /// Pusat peta: titik pertama yang bisa digambar, lalu posisi perangkat, lalu
  /// (kalau pemanggil memang memberi patokan) [RideMap.fallbackCenter].
  LatLng get _center {
    final coordinates = _contentCoordinates();
    if (coordinates.isNotEmpty) return coordinates.first;

    return widget.currentLocation ??
        widget.fallbackCenter ??
        kUnknownLocationCenter;
  }

  /// Zoom awal. Dipakai zoom negara saat aplikasi belum tahu posisi pengguna,
  /// supaya tidak menampilkan jalan di kota yang salah.
  double get _initialZoom {
    final known =
        _contentCoordinates().isNotEmpty ||
        widget.currentLocation != null ||
        widget.fallbackCenter != null;
    return known ? widget.initialZoom : kUnknownLocationZoom;
  }

  /// Menjadikan motor pusat pandangan — tapi tetap di tengah area peta yang **tidak**
  /// tertutup kartu bawah, karena [RideMap.fitPadding] dipakai sebagai bingkai layar.
  ///
  /// `CameraFit.coordinates` dengan satu titik memang menghasilkan zoom maksimum, jadi
  /// [RideMap.followZoom] yang menahannya di skala jalan, bukan skala genteng.
  void centerOnVehicle() {
    final vehicle = _to;
    if (vehicle == null) return;

    _controller.fitCamera(
      CameraFit.coordinates(
        coordinates: [LatLng(vehicle.lat, vehicle.lng)],
        padding: widget.fitPadding,
        maxZoom: widget.followZoom,
      ),
    );
  }

  /// Membingkai seluruh konten (rute + titik) supaya terlihat.
  ///
  /// Kalau belum ada konten sama sekali, peta justru diarahkan ke posisi perangkat
  /// ([centerOnCurrentLocation]) — bukan dibiarkan di tampilan netral.
  void fitToContent({bool animate = true}) {
    final coordinates = _contentCoordinates();
    if (coordinates.isEmpty) {
      centerOnCurrentLocation(animate: animate);
      return;
    }

    _controller.fitCamera(
      CameraFit.coordinates(
        coordinates: coordinates,
        padding: widget.fitPadding,
        maxZoom: 17,
      ),
    );
  }

  /// Menjadikan posisi perangkat sebagai pusat pandangan.
  ///
  /// Padding dipakai sebagai bingkai supaya titiknya tidak tertutup kartu bawah.
  /// Kalau posisi belum diketahui (izin ditolak / GPS mati), peta dipaku ke
  /// [kUnknownLocationCenter] pada zoom negara — lebih baik netral daripada
  /// menampilkan kota yang salah seolah itu posisi pengguna.
  void centerOnCurrentLocation({bool animate = true}) {
    final location = widget.currentLocation;

    if (location == null) {
      _controller.move(_center, _initialZoom);
      return;
    }

    if (!animate) {
      _controller.move(location, widget.initialZoom);
      return;
    }

    _controller.fitCamera(
      CameraFit.coordinates(
        coordinates: [location],
        padding: widget.fitPadding,
        maxZoom: widget.initialZoom,
      ),
    );
  }

  List<LatLng> _contentCoordinates() {
    if (widget.route.isNotEmpty) {
      return widget.route
          .map((point) => LatLng(point.lat, point.lng))
          .toList(growable: false);
    }

    return [
      if (widget.pickup != null) LatLng(widget.pickup!.lat, widget.pickup!.lng),
      if (widget.destination != null)
        LatLng(widget.destination!.lat, widget.destination!.lng),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: _center,
        initialZoom: _initialZoom,
        onTap: widget.onTap == null ? null : (_, point) => widget.onTap!(point),
        interactionOptions: InteractionOptions(
          flags: widget.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'id.connect.driver',
          maxNativeZoom: 19,
          maxZoom: 19,
        ),

        if (widget.route.length > 1)
          PolylineLayer(
            polylines: [
              // Casing putih + garis hijau = rute mudah dibaca di atas peta (gaya ojol).
              Polyline(
                points: widget.route
                    .map((point) => LatLng(point.lat, point.lng))
                    .toList(growable: false),
                strokeWidth: 8,
                color: Colors.white,
                borderStrokeWidth: 0,
              ),
              Polyline(
                points: widget.route
                    .map((point) => LatLng(point.lat, point.lng))
                    .toList(growable: false),
                strokeWidth: 4.5,
                color: widget.routeColor,
                borderStrokeWidth: 0,
              ),
            ],
          ),

        if (widget.pickup != null || widget.destination != null)
          MarkerLayer(markers: _staticMarkers()),

        // Titik "Anda di sini": hanya selama titik jemput belum ditetapkan — setelah
        // itu pin jemput sendiri yang menandai posisinya (tidak dobel).
        if (widget.currentLocation != null && widget.pickup == null)
          MarkerLayer(
            markers: [
              Marker(
                point: widget.currentLocation!,
                width: 40,
                height: 40,
                child: const CurrentLocationMarker(),
              ),
            ],
          ),

        if (_to != null)
          AnimatedBuilder(
            animation: _vehicle,
            builder: (context, _) {
              final point = _interpolatedPoint();
              final bearing = _interpolatedBearing();
              final size = widget.showVehiclePulse ? 46 * 1.7 : 46.0;

              return MarkerLayer(
                markers: [
                  Marker(
                    point: LatLng(point.lat, point.lng),
                    width: size,
                    height: size,
                    child: MotorcycleMarker(
                      bearingDegrees: bearing,
                      showPulse: widget.showVehiclePulse,
                    ),
                  ),
                ],
              );
            },
          ),

        const SimpleAttributionWidget(
          source: Text('© OpenStreetMap contributors'),
        ),
      ],
    );
  }

  List<Marker> _staticMarkers() {
    return [
      if (widget.pickup != null)
        Marker(
          point: LatLng(widget.pickup!.lat, widget.pickup!.lng),
          width: 40,
          height: 40,
          child: const PickupMarker(),
        ),
      if (widget.destination != null)
        Marker(
          point: LatLng(widget.destination!.lat, widget.destination!.lng),
          width: 40,
          height: 40,
          child: const DestinationMarker(),
        ),
    ];
  }

  ApiRoutePoint _interpolatedPoint() {
    final from = _from;
    final to = _to!;
    if (from == null) return to;

    final t = _vehicle.value;
    return ApiRoutePoint(
      lat: from.lat + (to.lat - from.lat) * t,
      lng: from.lng + (to.lng - from.lng) * t,
    );
  }

  double _interpolatedBearing() {
    if (_from == null) return _toBearing;
    return _fromBearing +
        _shortestAngleDelta(_fromBearing, _toBearing) * _vehicle.value;
  }

  /// Selisih sudut terpendek (−180°…180°) supaya ikon tidak berputar jauh saat
  /// arah berubah dari 350° ke 10°.
  static double _shortestAngleDelta(double from, double to) {
    final delta = (to - from) % 360;
    if (delta > 180) return delta - 360;
    if (delta < -180) return delta + 360;
    return delta;
  }
}
