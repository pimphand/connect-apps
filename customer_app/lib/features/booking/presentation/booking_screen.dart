import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/location/location_service.dart';
import '../../../core/maps/map_service.dart';
import '../../../core/maps/ride_map.dart';
import '../../../core/models/api_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../order/data/order_tracking_data.dart';
import '../data/booking_data.dart';
import 'location_picker_sheet.dart';

/// Titik mana yang sedang diisi saat pengguna berinteraksi dengan peta.
enum _Target { pickup, drop }

/// Layar pemesanan: peta Leaflet + titik jemput/tujuan + estimasi tarif server.
class BookingScreen extends ConsumerStatefulWidget {
  const BookingScreen({
    super.key,
    required this.serviceType,
    this.initialDestination,
  });

  final String serviceType;

  /// Terisi saat pengguna memilih lokasi tersimpan dari beranda.
  final ApiLocation? initialDestination;

  @override
  ConsumerState<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends ConsumerState<BookingScreen> {
  /// Peta berhenti bergerak selama ini → pusat kameranya menjadi titik terpilih
  /// (pola Gojek/Grab: geser peta, berhenti ±2 detik, titik terpasang).
  static const _mapIdle = Duration(seconds: 2);

  _Target _target = _Target.pickup;
  bool _resolvingTap = false;

  /// Pengguna sudah memilih titik jemput sendiri (lewat pencarian/peta) — lokasi
  /// perangkat yang datang belakangan tidak boleh menimpanya.
  bool _pickupChosenByUser = false;
  bool _locationErrorShown = false;

  /// Controller peta — dipakai memusatkan kamera ke titik yang sedang diedit,
  /// supaya pin di tengah layar selalu tepat di atasnya.
  MapController? _mapController;

  /// Timer jeda [kMapIdle]; berakhir = pusat kamera menjadi titik terpilih.
  Timer? _mapIdleTimer;

  /// Pusat kamera terakhir dari gerakan pengguna — bahan titik saat jeda berakhir.
  LatLng? _idleCenter;

  /// Gerakan pengguna (geser/pinch) sudah pernah terjadi. Tanpa penanda ini,
  /// penyetelan kamera programatik (layar baru dibuka, peta dipusatkan sendiri)
  /// akan disalahartikan sebagai pilihan pengguna.
  bool _idleArmed = false;

  @override
  void dispose() {
    _mapIdleTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(bookingProvider.notifier)
          .start(widget.serviceType, destination: widget.initialDestination);

      _scheduleCenter();

      if (widget.initialDestination != null) {
        _setTarget(_Target.pickup);
      }

      // Titik jemput default = lokasi penumpang saat ini (seperti Gojek/Grab).
      // Lokasi diambil dari `currentLocationProvider` yang dipakai bersama header
      // beranda, jadi GPS tidak dibaca dua kali. Kalau di beranda nilainya sudah
      // ada, langsung dipakai di sini (listener di `build` hanya untuk pembaruan).
      final current = ref.read(currentLocationProvider);
      if (current.hasValue) _applyCurrentLocation(current.requireValue);
    });
  }

  /// Isi titik jemput dari lokasi perangkat. Berjalan senyap: kegagalan tidak
  /// memblokir layar, pengguna tinggal memilih titik jemput manual.
  void _applyCurrentLocation(CurrentLocation location) {
    final place = location.place;

    if (place == null) {
      if (location.errorMessage != null && !_locationErrorShown) {
        _locationErrorShown = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${location.errorMessage} — tentukan titik jemput manual.',
            ),
            action: SnackBarAction(
              label: 'Pengaturan',
              onPressed: () =>
                  ref.read(locationServiceProvider).openAppSettings(),
            ),
          ),
        );
      }
      return;
    }

    // Titik jemput manual yang sudah dipilih pengguna selalu menang.
    if (_pickupChosenByUser || ref.read(bookingProvider).pickup != null) return;

    ref
        .read(bookingProvider.notifier)
        .setPickup(
          ApiLocation(
            address: place.address,
            lat: place.latitude,
            lng: place.longitude,
          ),
        );

    _setTarget(_Target.drop);
  }

  /// Ketukan peta = memilih koordinat untuk titik yang sedang aktif, lalu peta
  /// dipusatkan ke titik itu supaya pin di tengah layar tepat menunjuknya.
  Future<void> _onMapTap(LatLng point) async {
    _cancelIdle();
    await _applyPoint(point, advanceTarget: true);
  }

  /// Ganti titik yang sedang diedit. Kamera ikut dipusatkan ke titik baru (pin
  /// langsung tepat di atasnya) dan jeda idle lama dibatalkan.
  void _setTarget(_Target next) {
    _cancelIdle();
    setState(() => _target = next);
    _scheduleCenter();
  }

  /// Batalkan jeda [_mapIdle] — dipanggil tiap kali aplikasi (bukan pengguna)
  /// yang menggerakkan kamera atau titik berubah, supaya timer lama tidak
  /// menetapkan titik di lokasi yang sudah tidak relevan.
  void _cancelIdle() {
    _mapIdleTimer?.cancel();
    _idleArmed = false;
    _idleCenter = null;
  }

  /// Peta bergerak: tiap gerakan pengguna memulai ulang jeda [_mapIdle]. Saat
  /// peta benar-benar berhenti, pusat kameralah yang menjadi titik yang sedang
  /// diedit — persis pola Gojek/Grab: geser peta, berhenti, titik terpasang.
  ///
  /// Gerakan programatik (kamera dipusatkan sendiri) diabaikan selama pengguna
  /// belum pernah menggeser — kalau tidak, membuka layar saja sudah dianggap
  /// memilih titik. Alamat (reverse geocode) tetap dibaca sekali di akhir,
  /// bukan tiap frame, supaya menggeser terasa ringan.
  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    if (hasGesture) _idleArmed = true;
    if (!_idleArmed) return;

    _idleCenter = camera.center;
    _mapIdleTimer?.cancel();
    _mapIdleTimer = Timer(_mapIdle, _commitIdleCenter);
  }

  /// Jeda berakhir tanpa gerakan baru → pusat kamera menjadi titik terpilih.
  ///
  /// Gagal membaca alamat → titik lama tetap dipakai (snackbar), bukan
  /// menyimpan koordinat tanpa alamat.
  Future<void> _commitIdleCenter() async {
    if (!mounted) return;
    final point = _idleCenter;
    _idleArmed = false;
    _idleCenter = null;
    if (point == null || _resolvingTap) return;

    // Peta berhenti tanpa berpindah (mis. pinch zoom di tempat) → titik sudah
    // benar, tidak perlu geocode ulang.
    final state = ref.read(bookingProvider);
    final active = _target == _Target.pickup ? state.pickup : state.drop;
    if (active != null &&
        (active.lat - point.latitude).abs() < 1e-6 &&
        (active.lng - point.longitude).abs() < 1e-6) {
      return;
    }

    await _applyPoint(point, advanceTarget: false);
  }

  /// Baca alamat satu titik (reverse geocode sekali) lalu jadikan titik
  /// untuk [advanceTarget] yang sedang aktif.
  Future<void> _applyPoint(LatLng point, {required bool advanceTarget}) async {
    if (_resolvingTap) return;
    setState(() => _resolvingTap = true);

    // Target ditangkap sebelum await: memindah target selagi alamat dibaca
    // tidak boleh mengalihkan hasil ke kolom yang salah.
    final target = _target;

    try {
      final resolved = await ref
          .read(mapServiceProvider)
          .reverseGeocode(latitude: point.latitude, longitude: point.longitude);

      final location = ApiLocation(
        address: resolved.address,
        lat: resolved.latitude,
        lng: resolved.longitude,
      );

      if (!mounted) return;
      final notifier = ref.read(bookingProvider.notifier);
      if (target == _Target.pickup) {
        _pickupChosenByUser = true;
        notifier.setPickup(location);
        // Ketukan peta: titik jemput terpasang → langsung lanjut pilih tujuan.
        // Penetapan lewat jeda peta berhenti tidak berpindah target — pengguna
        // memang sedang menyesuaikan titik itu.
        if (advanceTarget) _setTarget(_Target.drop);
      } else {
        notifier.setDrop(location);
      }
      _scheduleCenter();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak bisa membaca alamat titik itu')),
        );
      }
    } finally {
      if (mounted) setState(() => _resolvingTap = false);
    }
  }

  void _onMapReady(MapController controller) {
    _mapController = controller;
    _scheduleCenter();
  }

  /// Pusatkan kamera ke titik yang sedang diedit — pin selalu tepat di atasnya,
  /// seperti pemilih lokasi di Gojek/Grab. Titiknya belum ada (mis. tujuan
  /// pertama kali) → pusatkan ke titik yang tersimpan, lalu posisi perangkat,
  /// sebagai titik awal.
  void _centerOnActive() {
    final controller = _mapController;
    if (controller == null || !mounted) return;

    final state = ref.read(bookingProvider);
    final active = _target == _Target.pickup ? state.pickup : state.drop;
    final fallback = state.pickup ?? state.drop;
    final device = ref.read(currentLocationProvider).valueOrNull?.coordinates;

    LatLng? target;
    if (active != null) {
      target = LatLng(active.lat, active.lng);
    } else if (fallback != null) {
      target = LatLng(fallback.lat, fallback.lng);
    } else if (device != null) {
      target = LatLng(device.latitude, device.longitude);
    }
    if (target == null) return;

    final camera = controller.camera;
    // Peta masih di zoom negara (posisi pengguna belum diketahui) → langsung ke
    // zoom jalan, supaya pin tidak tampak melayang di atas peta seluruh Indonesia.
    final zoom = camera.zoom <= kUnknownLocationZoom ? 15.0 : camera.zoom;
    controller.move(target, zoom);
  }

  /// Pusatkan pada frame berikutnya — aman dipanggil dari listener provider
  /// yang berjalan di tengah proses build.
  void _scheduleCenter() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _centerOnActive();
    });
  }

  Future<void> _pickLocation(_Target target) async {
    _setTarget(target);

    if (target == _Target.pickup) _pickupChosenByUser = true;

    final result = await LocationPickerSheet.show(
      context,
      title: target == _Target.pickup ? 'Titik jemput' : 'Tujuan',
    );
    if (result == null || !mounted) return;

    final location = ApiLocation(
      address: result.address,
      lat: result.latitude,
      lng: result.longitude,
    );

    final notifier = ref.read(bookingProvider.notifier);
    if (target == _Target.pickup) {
      notifier.setPickup(location);
      _setTarget(_Target.drop);
    } else {
      notifier.setDrop(location);
      _cancelIdle();
      _scheduleCenter();
    }
  }

  Future<void> _submitOrder() async {
    final order = await ref.read(bookingProvider.notifier).createOrder();
    if (!mounted) return;

    if (order == null) {
      final message = ref.read(bookingProvider).errorMessage;
      if (message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
      return;
    }

    // Setelah order dibuat, pengguna masuk ke layar pencarian driver.
    context.pushReplacement(AppRoutes.orderSearching(order.id));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bookingProvider);
    final currentLocation = ref.watch(currentLocationProvider);

    // Lokasi bisa selesai dibaca setelah layar ini dibuka (kalau belum ada di
    // cache): terapkan titik jemput begitu nilainya tiba.
    ref.listen(currentLocationProvider, (_, next) {
      if (next.hasValue) _applyCurrentLocation(next.requireValue);
    });

    // Koordinat perangkat untuk memusatkan peta. Tetap dipakai walau alamatnya
    // belum berhasil diterjemahkan, supaya peta menampilkan posisi asli
    // pengguna — bukan titik bawaan di kota lain.
    final devicePoint = currentLocation.valueOrNull?.coordinates;

    // Titik yang sedang aktif diwakili pin di tengah layar (ikut saat peta
    // digeser); yang tidak sedang diedit tetap penanda statisnya — tidak ganda.

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: RideMap(
              pickup: _target == _Target.pickup ? null : state.pickup,
              destination: _target == _Target.drop ? null : state.drop,
              route: state.previewRoute,
              currentLocation: devicePoint == null
                  ? null
                  : LatLng(devicePoint.latitude, devicePoint.longitude),
              onTap: _onMapTap,
              // Ikon mengikuti target yang sedang diedit: tujuan = pin merah,
              // titik jemput = penanda orang biru (sesuai referensi).
              centerPinIcon: _target == _Target.drop
                  ? AppIcons.locationPin
                  : AppIcons.personFilled,
              centerPinColor: _target == _Target.drop
                  ? AppColors.error
                  : AppColors.info,
              onPositionChanged: _onMapPositionChanged,
              onMapReady: _onMapReady,
              // autoFit dimatikan: kamera hanya dipusatkan lewat _centerOnActive,
              // supaya pin selalu tepat di atas titik yang sedang diedit.
              autoFit: false,
              fitPadding: const EdgeInsets.fromLTRB(60, 180, 60, 320),
            ),
          ),

          // Back button
          Positioned(
            top: MediaQuery.of(context).padding.top + AppSpacing.md,
            left: AppSpacing.lg,
            child: MapFloatingButton(
              icon: AppIcons.back,
              onPressed: () => context.pop(),
            ),
          ),

          // Kartu titik jemput & tujuan
          Positioned(
            top: MediaQuery.of(context).padding.top + AppSpacing.md,
            right: AppSpacing.lg,
            left: 70,
            child: _LocationCard(
              pickup: state.pickup,
              destination: state.drop,
              target: _target,
              busy: _resolvingTap,
              locating: currentLocation.isLoading,
              onPickupTap: () => _pickLocation(_Target.pickup),
              onDestinationTap: () => _pickLocation(_Target.drop),
              onTargetChanged: _setTarget,
            ),
          ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BookingBottomSheet(
              state: state,
              onSubmit: _submitOrder,
              onRetry: () => ref.read(bookingProvider.notifier).retry(),
              onSelectVoucher: () => _selectVoucher(state),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _selectVoucher(BookingState state) async {
    final selected = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          _VoucherSheet(vouchers: state.vouchers, selected: state.voucherCode),
    );

    if (!mounted || selected == null) return;
    await ref
        .read(bookingProvider.notifier)
        .selectVoucher(selected.isEmpty ? null : selected);
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.pickup,
    required this.destination,
    required this.target,
    required this.busy,
    required this.locating,
    required this.onPickupTap,
    required this.onDestinationTap,
    required this.onTargetChanged,
  });

  final ApiLocation? pickup;
  final ApiLocation? destination;
  final _Target target;
  final bool busy;

  /// Sedang membaca posisi perangkat untuk mengisi titik jemput.
  final bool locating;
  final VoidCallback onPickupTap;
  final VoidCallback onDestinationTap;
  final ValueChanged<_Target> onTargetChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.xs),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          _LocationRow(
            label: 'Jemput',
            // `place_outlined` seragam untuk kedua baris (stepper alamat, §6 redesain).
            icon: AppIcons.locationLabel,
            color: AppColors.primary,
            address: pickup?.address,
            hint: locating
                ? 'Mencari lokasi saat ini…'
                : 'Tentukan titik jemput',
            active: target == _Target.pickup,
            onTap: () {
              onTargetChanged(_Target.pickup);
              onPickupTap();
            },
          ),
          const Divider(height: 1),
          _LocationRow(
            label: 'Tujuan',
            icon: AppIcons.locationLabel,
            color: AppColors.error,
            address: destination?.address,
            hint: 'Mau ke mana?',
            active: target == _Target.drop,
            onTap: () {
              onTargetChanged(_Target.drop);
              onDestinationTap();
            },
          ),
        ],
      ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  const _LocationRow({
    required this.label,
    required this.icon,
    required this.color,
    required this.address,
    required this.hint,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final String? address;
  final String hint;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Baris terpilih ditandai garis + latar yang bergerak halus (AnimatedContainer,
    // §5.2) — bukan muncul mendadak saat target berganti.
    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppDuration.fast),
        curve: AppCurve.standard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: active ? AppColors.primaryLight : Colors.transparent,
          border: Border.all(
            color: active ? AppColors.primary : Colors.transparent,
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address ?? hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: address == null
                          ? FontWeight.w400
                          : FontWeight.w500,
                      color: address == null
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            if (active)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: const Text(
                  'AKTIF',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BookingBottomSheet extends ConsumerWidget {
  const _BookingBottomSheet({
    required this.state,
    required this.onSubmit,
    required this.onRetry,
    required this.onSelectVoucher,
  });

  final BookingState state;
  final Future<void> Function() onSubmit;
  final VoidCallback onRetry;
  final VoidCallback onSelectVoucher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estimate = state.estimate;
    final busy = state.status == BookingStatus.creatingOrder;

    // Order aktif membuat server menolak order baru (`ACTIVE_ORDER_EXISTS`). Ditawarkan
    // di sini supaya pengguna tidak mengisi seluruh formulir hanya untuk ditolak.
    final activeOrder = ref.watch(activeOrderProvider).valueOrNull;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        MediaQuery.of(context).padding.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          if (activeOrder != null) ...[
            _ActiveOrderBanner(
              order: activeOrder,
              // Setelah kembali dari layar order, muat ulang supaya banner hilang kalau
              // order itu sudah selesai/dibatalkan di sana.
              onOpen: () async {
                await context.push(activeOrderRoute(activeOrder));
                ref.invalidate(activeOrderProvider);
              },
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  switch (state.serviceType) {
                    'motor' => 'MOTOR',
                    'car' => 'MOBIL',
                    _ => 'OJEK',
                  },
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              const Spacer(),
              if (estimate != null)
                // Angka berubah dengan crossfade — tidak loncat (§5.2).
                CrossfadeText(
                  formatRupiah(estimate.total),
                  style: AppTypography.price,
                ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          if (!state.hasRoutePoints)
            const Text(
              'Tentukan titik jemput dan tujuan lewat pencarian, atau ketuk peta.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            )
          else if (state.status == BookingStatus.calculatingFare)
            const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: AppSpacing.md),
                Text(
                  'Menghitung tarif…',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            )
          else if (estimate == null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ErrorState(
                  message: state.errorMessage ?? 'Tarif belum bisa dihitung',
                  onRetry: onRetry,
                ),
              ],
            )
          else ...[
            // Rincian tarif (dasar/jarak/biaya platform/diskon) disembunyikan —
            // yang tampil hanya total (permintaan 9 Okt 2026).
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Text(
                    formatDistance(estimate.distanceMeters),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  CrossfadeText(
                    'Total ${formatRupiah(estimate.total)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            Row(
              children: [
                const Text('Voucher', style: AppTypography.sectionTitle),
                const Spacer(),
                TextButton(
                  onPressed: onSelectVoucher,
                  child: Text(
                    state.voucherCode ?? 'Pilih voucher',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.sm),

            // Metode pembayaran dari GET /payment-methods
            if (state.paymentMethods.isNotEmpty)
              Column(
                children: state.paymentMethods
                    .map(
                      (method) => _PaymentMethodTile(
                        method: method,
                        selected: method.id == state.selectedPaymentMethodId,
                        onTap: () => ref
                            .read(bookingProvider.notifier)
                            .selectPaymentMethod(method.id),
                      ),
                    )
                    .toList(growable: false),
              ),

            if (state.errorMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                state.errorMessage!,
                style: const TextStyle(fontSize: 13, color: AppColors.error),
              ),
            ],

            const SizedBox(height: AppSpacing.md),

            AppButton(
              label: busy ? 'Membuat pesanan…' : 'Pesan sekarang',
              loading: busy,
              onPressed: state.canOrder && !busy ? onSubmit : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Penanda bahwa penumpang masih punya order berjalan, dengan tombol menuju order itu.
class _ActiveOrderBanner extends StatelessWidget {
  const _ActiveOrderBanner({required this.order, required this.onOpen});

  final ApiOrder order;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(AppIcons.walk, size: 20, color: AppColors.warning),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Masih ada pesanan berjalan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Selesaikan dulu sebelum memesan lagi · ${order.code}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Lihat pesanan berjalan',
            variant: AppButtonVariant.outlined,
            icon: AppIcons.navigation,
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}

class _PaymentMethodTile extends StatelessWidget {
  const _PaymentMethodTile({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final ApiPaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Opsi terpilih: garis + latar bergerak halus (AnimatedContainer, §5.2).
    return InkWell(
      onTap: method.available ? onTap : null,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppDuration.fast),
        curve: AppCurve.standard,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryLight : Colors.transparent,
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(
              method.id == 'cash'
                  ? AppIcons.payment
                  : AppIcons.wallet,
              size: 20,
              color: method.available
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    method.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: method.available
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    method.available
                        ? method.description
                        : '${method.description} (saldo belum cukup)',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                AppIcons.radioOn,
                color: AppColors.primary,
                size: 20,
              )
            else
              const Icon(
                AppIcons.radioOff,
                color: AppColors.border,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

class _VoucherSheet extends StatelessWidget {
  const _VoucherSheet({required this.vouchers, required this.selected});

  final List<ApiVoucher> vouchers;
  final String? selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        MediaQuery.of(context).padding.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pilih voucher', style: AppTypography.sectionTitle),
          const SizedBox(height: AppSpacing.md),
          if (vouchers.isEmpty)
            const Text(
              'Belum ada voucher yang bisa dipakai untuk tarif ini.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            )
          else
            ...vouchers.map(
              // `Material` transparan supaya latar & efek ketukan ListTile tidak
              // tertutup DecoratedBox milik sheet.
              (voucher) => Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    AppIcons.promo,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    '${voucher.code} · '
                    '${formatVoucherBenefit(type: voucher.type, value: voucher.value, discount: voucher.discount)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    voucher.description,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: voucher.code == selected
                      ? const Icon(AppIcons.success, color: AppColors.primary)
                      : null,
                  onTap: () => Navigator.of(context).pop(voucher.code),
                ),
              ),
            ),
          if (vouchers.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(context).pop(''),
              child: const Text('Tanpa voucher'),
            ),
        ],
      ),
    );
  }
}
