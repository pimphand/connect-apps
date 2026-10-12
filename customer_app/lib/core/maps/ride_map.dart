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
/// Dipakai bersama oleh layar booking, pencarian driver, dan pelacakan. Alasan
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
    this.centerPinIcon,
    this.centerPinColor,
    this.onPositionChanged,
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
  ///
  /// Hanya dipakai untuk **laporan pertama** (jarak antar laporan belum diketahui). Untuk
  /// laporan berikutnya durasinya dihitung dari jarak waktu antar laporan (± 5 detik,
  /// `locationReportInterval`) dan dijepit antara 400 ms dan 8 detik — supaya ikon meluncur
  /// terus-menerus mengikuti laporan GPS, bukan 1,2 detik lalu berhenti menunggu laporan
  /// berikutnya (gerak patah-patah). Sama persis dengan perilaku `driver_app` — lihat
  /// `docs/customer_app_redesign.md` §5.3.
  final Duration vehicleAnimation;
  final bool showVehiclePulse;
  final void Function(LatLng point)? onTap;

  /// Ikon & warna **pin tengah**: penanda titik yang sedang dipilih, dipaku di tengah
  /// layar sementara peta bergerak di bawahnya (gaya Gojek/Grab), lihat [CenterPinMarker].
  ///
  /// `centerPinIcon` null = tanpa pin. Pemanggil (layar booking) memakai pin ini sebagai
  /// satu-satunya penanda titik aktif: pengguna menggeser peta, lalu [onPositionChanged]
  /// melaporkan pusat kamera; setelah peta berhenti ±2 detik, pemanggil menetapkan
  /// titik dari pusat itu.
  final IconData? centerPinIcon;
  final Color? centerPinColor;

  /// Pembaruan posisi kamera (`MapOptions.onPositionChanged`).
  ///
  /// `hasGesture` = true untuk gerakan pengguna (geser/pinch), false untuk penyetelan
  /// kamera programatik — pemanggil memakainya untuk membedakan pilihan pengguna dari
  /// kamera yang dipindah aplikasi sendiri.
  final PositionCallback? onPositionChanged;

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

  /// Waktu terakhir posisi motor berubah; jaraknya menjadi durasi interpolasi berikutnya
  /// (lihat [RideMap.vehicleAnimation]).
  DateTime? _lastVehicleMoveAt;

  /// Titik terakhir yang sudah dipakai menggerakkan kamera — mencegah penyetelan kamera
  /// berulang tiap frame saat yang bergerak hanya arah, bukan posisi.
  ApiRoutePoint? _lastFollowed;

  /// Batas durasi interpolasi adaptif: terlalu cepat membuat gerakan tak terasa, terlalu
  /// lambat membuat laporan baru selalu datang sebelum animasi selesai sehingga animasi terus
  /// dimulai ulang dan ikon praktis diam di tempat.
  static const _minVehicleAnimation = Duration(milliseconds: 400);
  static const _maxVehicleAnimation = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    _to = widget.vehicle;
    _toBearing = widget.vehicleBearing;
    _vehicle.addListener(_onVehicleTick);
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

    if (target == null) {
      // Perjalanan selesai (atau isi peta dilepas): ikon motor terakhir harus ikut hilang.
      // Kalau dibiarkan, `_to` masih menunjuk titik terakhir order lama dan posisi driver
      // tampak "nyangkut" di peta. Karena tidak ada tujuan untuk diikuti, penanda posisi
      // kembali ke [RideMap.currentLocation] — titik asli dari GPS perangkat.
      if (_to != null) {
        _vehicle.stop();
        _from = null;
        _to = null;
        _fromBearing = 0;
        _toBearing = 0;
        _lastVehicleMoveAt = null;
        _lastFollowed = null;
      }
    } else if (moved) {
      // Mulai dari **posisi yang sedang tampil di layar**. Memakai tujuan animasi sebelumnya
      // membuat ikon melompat maju, memakai titik awalnya membuat mundur — keduanya terjadi
      // kalau laporan baru tiba sebelum animasi lama selesai.
      final displayed = _to == null ? target : _interpolatedPoint();
      final displayedBearing = _interpolatedBearing();
      _from = displayed;
      _fromBearing = displayedBearing;
      _to = target;
      _toBearing = widget.vehicleBearing;

      // Durasi mengikuti jarak waktu antar laporan (± 5 detik) supaya gerakannya
      // tersambung dengan laporan berikutnya. Laporan pertama memakai durasi bawaan.
      // Reduce-motion (preferensi aksesibilitas sistem): tanpa interpolasi — langsung
      // snap ke titik baru, tetapi kamera tetap dipindah supaya tampilan tidak tertinggal.
      final now = DateTime.now();
      final gap = _lastVehicleMoveAt == null
          ? null
          : now.difference(_lastVehicleMoveAt!);
      _lastVehicleMoveAt = now;

      if (MediaQuery.disableAnimationsOf(context)) {
        _from = null;
        if (widget.followVehicle) _centerOn(target);
      } else {
        _vehicle.duration = gap == null
            ? widget.vehicleAnimation
            : Duration(
                milliseconds: gap.inMilliseconds.clamp(
                  _minVehicleAnimation.inMilliseconds,
                  _maxVehicleAnimation.inMilliseconds,
                ),
              );

        _vehicle.forward(from: 0).whenComplete(() {
          // Posisi berikutnya bisa datang sebelum animasi ini selesai (mis. laporan
          // terakhir sebelum driver tiba, lalu laporan "tiba" sesaat setelahnya). Animasi
          // lama yang dibatalkan juga memanggil `whenComplete`, dan kalau ia membersihkan
          // `_from` milik animasi yang **sedang** berjalan, ikon akan melompat ke titik
          // baru alih-alih bergerak. Nilai < 1 berarti animasi ini sudah digantikan.
          if (_vehicle.value < 1) return;

          _from = null;
        });
      }
    } else if (widget.vehicleBearing != oldWidget.vehicleBearing) {
      // Arah berubah tanpa posisi berubah (putaran di tempat / jalan berbelok): putar dari
      // sudut yang sedang tampil, dan posisinya ikut dikunci supaya interpolasi bearing tidak
      // dibatalkan oleh penilaian `_from == null`.
      if (MediaQuery.disableAnimationsOf(context)) {
        _from = null;
        _toBearing = widget.vehicleBearing;
      } else {
        final displayed = _interpolatedPoint();
        final displayedBearing = _interpolatedBearing();
        _from = displayed;
        _fromBearing = displayedBearing;
        _toBearing = widget.vehicleBearing;
        _vehicle.forward(from: 0);
      }
    }

    if (!widget.autoFit) return;

    // Mode ikuti motor: kamera hanya digerakkan posisi motor. Saat mode ini baru
    // dimatikan (leg berganti, mis. pengantaran selesai) rute baru tetap perlu dipasang.
    final followChanged = widget.followVehicle != oldWidget.followVehicle;
    if (widget.followVehicle) {
      // Kamera TIDAK dipindah sekali di sini: kalau hanya dipindah saat laporan tiba,
      // kamera melompat tiap 5 detik sementara ikon meluncur halus — dua gerakan yang
      // saling bertabrakan. Pengikutannya berjalan tiap frame lewat [_onVehicleTick];
      // yang dibutuhkan di sini hanya penyetelan awal saat mode ini baru dinyalakan.
      if (followChanged && _to != null) {
        final point = _interpolatedPoint();
        _lastFollowed = point;
        _centerOn(point);
      }
      return;
    }

    if (followChanged ||
        _contentSignature(widget) != _contentSignature(oldWidget)) {
      if (_hasContent || widget.currentLocation != null) fitToContent();
      return;
    }

    // Posisi perangkat yang tidak diketahui (izin dicabut / GPS gagal) tidak menggerakkan
    // kamera: mengarahkannya ke tampilan netral akan membuat peta melompat jauh dari
    // pengguna. Titik terakhir lebih berguna daripada kota salah.
    //
    // Kedatangan GPS SETELAH peta dibangun harus menggerakkan kamera selama belum ada
    // konten — kalau tidak, peta tertahan di tampilan netral (bukti:
    // `test/map_current_location_test.dart`).
    final locationChanged =
        !_sameLatLng(widget.currentLocation, oldWidget.currentLocation);
    final locationKnown = widget.currentLocation != null;
    if (locationChanged && locationKnown && !_hasContent) fitToContent();
  }

  @override
  void dispose() {
    _vehicle.removeListener(_onVehicleTick);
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
    _centerOn(vehicle);
  }

  /// Pusatkan kamera ke satu titik (dipakai [centerOnVehicle] dan pengikut tiap frame).
  void _centerOn(ApiRoutePoint point) {
    _controller.fitCamera(
      CameraFit.coordinates(
        coordinates: [LatLng(point.lat, point.lng)],
        padding: widget.fitPadding,
        maxZoom: widget.followZoom,
      ),
    );
  }

  /// Pengikut kamera tiap frame animasi.
  ///
  /// Saat mode ikuti motor aktif, kamera bergerak **bersama** ikon dari titik lama ke titik
  /// baru, bukan melompat ke titik baru begitu laporan tiba. Tanpa ini, ikon mulus tetapi
  /// peta lompat-lompat tiap laporan (± 5 detik) dan gerakannya tampak patah-patah.
  void _onVehicleTick() {
    if (!mounted || !widget.followVehicle) return;
    if (_to == null) return;

    final point = _interpolatedPoint();
    // Saat yang berubah hanya arah, titiknya tetap — lewati agar kamera tidak disetel ulang
    // tiap frame animasi putaran.
    if (point.lat == _lastFollowed?.lat && point.lng == _lastFollowed?.lng) return;

    _lastFollowed = point;
    _centerOn(point);
  }

  /// Menggambar ulang kamera supaya seluruh konten (rute + titik) terlihat.
  void fitToContent({bool animate = true}) {
    final coordinates = _contentCoordinates();
    if (coordinates.isEmpty) {
      // Tanpa konten (mis. order selesai), kamera kembali ke posisi perangkat — bukan
      // tertahan di titik akhir perjalanan lama (lihat §5.3 butir 5).
      final location = widget.currentLocation;
      if (location != null) {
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
        return;
      }
      if (!animate) {
        _controller.move(_center, _initialZoom);
      }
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
    final map = FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: _center,
        initialZoom: _initialZoom,
        onTap: widget.onTap == null ? null : (_, point) => widget.onTap!(point),
        onPositionChanged: widget.onPositionChanged,
        interactionOptions: InteractionOptions(
          flags: widget.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'id.connect.customer',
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

      ],
    );

    final pinIcon = widget.centerPinIcon;
    if (pinIcon == null) return map;

    // Pin diam di tengah layar: peta yang bergerak di bawahnya, bukan marker di
    // koordinat — penanda tetap terlihat walau kamera jauh dari titik, dan pusat
    // kameralah yang menjadi titik saat peta berhenti digeser. IgnorePointer
    // supaya pin menangkap tepat satu layer: gestur peta tetap utuh.
    return Stack(
      fit: StackFit.expand,
      children: [
        map,
        IgnorePointer(
          child: Center(
            child: CenterPinMarker(
              icon: pinIcon,
              color: widget.centerPinColor ?? AppColors.info,
            ),
          ),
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
