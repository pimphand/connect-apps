import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/router/app_router.dart';
import '../../../core/location/location_service.dart';
import '../../../core/maps/ride_map.dart';
import '../../../core/models/driver_models.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../active_order/data/active_order_data.dart';
import '../../active_order/data/route_map_content.dart';
import '../../auth/data/auth_controller.dart';
import '../../driver/data/driver_data.dart';
import '../../offers/data/offer_countdown.dart';
import '../../offers/data/offer_route_preview.dart';
import '../../offers/data/offers_data.dart';
import '../../settings/data/settings_data.dart';
import '../../wallet/data/wallet_data.dart';

/// Beranda driver: peta, sakelar Online, dan panel order masuk.
///
/// Yang menentukan seluruh layar ini hanya dua pertanyaan — "apakah saya Online?" dan
/// "apakah saya sedang punya order?" (aturan §11). Sisanya (pantau tawaran, lapor lokasi,
/// tampilkan kartu) mengikuti jawaban keduanya, bukan timer.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driver = ref.watch(currentDriverProvider);
    final profile = driver?.profile;
    final online = profile?.isOnline ?? false;
    final activeOrderId = ref.watch(activeOrderIdProvider);

    // Tawaran hanya dipantau saat Online dan tanpa order aktif: kuncinya `bool`, jadi begitu
    // keadaan ini tidak lagi berlaku, provider (dan socket feed-nya) ikut dibuang.
    final offersEnabled = online && activeOrderId == null;
    final offers = ref.watch(offersProvider(offersEnabled));

    // Siklus hidup pelapor lokasi: hidup selama Online atau ada order aktif.
    ref.watch(driverLocationReporterProvider);

    final availability = ref.watch(availabilityProvider);

    // Satuan jarak pilihan driver; jarak tetap datang dari server dalam meter.
    final distanceUnit = ref.watch(settingsProvider).distanceUnit;

    // Pratinjau rute penumpang: satu kartu yang diminta driver, diambil sekali (§10.3).
    final previewOrderId = ref.watch(offerRoutePreviewOrderProvider);
    final previews = ref.watch(offerRoutePreviewProvider);
    final previewOffer = previewOrderId == null ? null : offers.byId(previewOrderId);
    final preview = previewOrderId == null ? null : previews[previewOrderId];

    // Order aktif (kalau ada) memegang rutenya sendiri. Dibaca di sini juga — bukan hanya di
    // `_ActiveOrderBanner` — karena petanya yang menggambar rute itu, dan provider yang sama
    // dipakai bersama supaya tidak ada permintaan kedua.
    final activeOrder = activeOrderId == null
        ? null
        : ref.watch(activeOrderProvider(activeOrderId));
    final mapContent = routeMapContent(
      activeOrder: activeOrder,
      previewOffer: previewOffer,
      preview: preview,
    );

    // Pesan sekali-tampil dari aksi Terima (mis. "Kecepatan, sudah diambil driver lain").
    ref.listen(offersProvider(offersEnabled), (_, next) {
      final notice = next.notice;
      if (notice == null) return;

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
      ref.read(offersProvider(offersEnabled).notifier).dismissNotice();
    });

    ref.listen(availabilityProvider, (_, next) {
      final message = next.errorMessage;
      if (message == null) return;

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    });

    // Pratinjau tawaran tidak relevan lagi begitu order diambil: peta beralih ke rute order
    // aktif. Pilihannya direset supaya tidak "hidup kembali" setelah perjalanan selesai dan
    // driver kembali ke beranda.
    ref.listen(activeOrderIdProvider, (_, next) {
      if (next != null) ref.read(offerRoutePreviewOrderProvider.notifier).state = null;
    });

    final current = ref.watch(currentLocationProvider).valueOrNull;
    final point = current?.coordinates;

    // Saldo dompet ikut ditampilkan di beranda karena dari sinilah order tunai dibayarkan
    // biaya layanannya: driver perlu melihat angkanya sebelum menerima order, bukan setelah
    // penyelesaian ditolak karena saldo kurang. Batas untuk Online juga dipakai di sini supaya
    // sakelarnya tidak bisa dinyalakan saat saldonya masih kurang (server tetap memeriksa).
    final wallet = ref.watch(walletProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: RideMap(
              // Isi peta ditentukan `routeMapContent` (satu aturan untuk beranda & order
              // aktif): saat ada order aktif yang digambar adalah rute order itu — driver →
              // titik jemput — sedangkan pratinjau tawaran hanya berlaku sebelum ACC.
              pickup: mapContent.pickup,
              destination: mapContent.destination,
              route: mapContent.route,
              vehicle: mapContent.vehicle,
              vehicleBearing: mapContent.vehicleBearing,
              currentLocation: point == null
                  ? null
                  : LatLng(point.latitude, point.longitude),
              // Beri ruang bawah untuk panel tawaran/order aktif.
              fitPadding: const EdgeInsets.fromLTRB(56, 140, 56, 380),
            ),
          ),

          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: MapHeader(
              title: profile?.name ?? 'Driver',
              subtitle: [
                if (profile != null && profile.plateNumber.isNotEmpty) profile.plateNumber,
                current?.label ?? 'Lokasi belum diketahui',
              ].join(' · '),
              leading: Icon(
                profile?.vehicleType == 'car' ? Icons.directions_car : Icons.two_wheeler,
                color: Colors.white,
                size: 18,
              ),
              trailing: _OnlineToggle(
                online: online,
                busy: availability.busy,
                // Sakelarnya sengaja tidak dimatikan saat saldo kurang: penolakannya datang
                // dari server (`DRIVER_BALANCE_TOO_LOW`) dan pesannya muncul sebagai snackbar —
                // satu sumber kebenaran, bukan aturan yang disalin ulang di klien.
                onChanged: (value) =>
                    ref.read(availabilityProvider.notifier).setOnline(value),
              ),
            ),
          ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BottomPanel(
              activeOrderId: activeOrderId,
              online: online,
              offers: offers,
              balance: wallet.wallet == null ? null : wallet.balance,
              minOnlineBalance: wallet.wallet?.minOnlineBalance ?? 0,
              onOpenWallet: () => context.push(AppRoutes.wallet),
              distanceUnit: distanceUnit,
              previews: previews,
              previewOrderId: previewOrderId,
              onRefresh: () => ref.read(offersProvider(offersEnabled).notifier).refresh(),
              onAccept: (offer) =>
                  ref.read(offersProvider(offersEnabled).notifier).accept(offer),
              onDecline: (offer) =>
                  ref.read(offersProvider(offersEnabled).notifier).decline(offer),
              onTogglePreview: (orderId) => _togglePreview(ref, orderId),
            ),
          ),
        ],
      ),
    );
  }
}

/// Membuka/menutup pratinjau rute satu kartu.
///
/// Menutup pratinjau **tidak** membuang cache rutenya: membukanya lagi memakai geometri yang
/// sudah diunduh, bukan meminta ulang ke server.
void _togglePreview(WidgetRef ref, String orderId) {
  final selection = ref.read(offerRoutePreviewOrderProvider.notifier);

  if (ref.read(offerRoutePreviewOrderProvider) == orderId) {
    selection.state = null;
    return;
  }

  selection.state = orderId;
  unawaited(ref.read(offerRoutePreviewProvider.notifier).load(orderId));
}

/// Sakelar Online/Offline.
///
/// Nonaktif selama permintaan berjalan: status ditentukan server, jadi menekannya dua kali
/// hanya akan membuat dua permintaan yang berlomba menentukan keadaan akhir.
class _OnlineToggle extends StatelessWidget {
  const _OnlineToggle({
    required this.online,
    required this.busy,
    required this.onChanged,
  });

  final bool online;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          online ? 'Online' : 'Offline',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        if (busy)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          )
        else
          Switch(
            value: online,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primary,
          ),
      ],
    );
  }
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.activeOrderId,
    required this.online,
    required this.offers,
    required this.balance,
    required this.minOnlineBalance,
    required this.onOpenWallet,
    required this.distanceUnit,
    required this.previews,
    required this.previewOrderId,
    required this.onRefresh,
    required this.onAccept,
    required this.onDecline,
    required this.onTogglePreview,
  });

  final String? activeOrderId;
  final bool online;
  final OffersState offers;

  /// `null` selama saldonya belum terbaca; barisnya tetap tampil supaya tata letaknya tidak
  /// bergeser saat angkanya tiba.
  final int? balance;

  /// Batas saldo untuk boleh Online, dari server (`GET /driver/wallet`). `0` selama belum
  /// terbaca — `_OfflineHint` sendiri yang memutuskan kapan angkanya layak ditampilkan.
  final int minOnlineBalance;
  final VoidCallback onOpenWallet;
  final DistanceUnit distanceUnit;
  final Map<String, OfferRoutePreview> previews;
  final String? previewOrderId;
  final VoidCallback onRefresh;
  final ValueChanged<DriverOffer> onAccept;
  final ValueChanged<DriverOffer> onDecline;
  final ValueChanged<String> onTogglePreview;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -4))],
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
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
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          _WalletRow(balance: balance, onTap: onOpenWallet),
          const SizedBox(height: AppSpacing.md),

          if (activeOrderId != null)
            _ActiveOrderBanner(orderId: activeOrderId!)
          else if (!online)
            _OfflineHint(balance: balance, minOnlineBalance: minOnlineBalance)
          else
            _OffersSection(
              offers: offers,
              distanceUnit: distanceUnit,
              previews: previews,
              previewOrderId: previewOrderId,
              onRefresh: onRefresh,
              onAccept: onAccept,
              onDecline: onDecline,
              onTogglePreview: onTogglePreview,
            ),
        ],
      ),
    );
  }
}

class _ActiveOrderBanner extends ConsumerWidget {
  const _ActiveOrderBanner({required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activeOrderProvider(orderId));
    final order = state.order;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Order aktif', style: AppTypography.sectionTitle),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order?.code ?? orderId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  OrderStatusBadge(status: state.status),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                order == null
                    ? 'Memuat detail order…'
                    : '${order.pickup.address} → ${order.drop.address}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppButton(
          label: state.nextAction?.label ?? 'Buka order',
          onPressed: () => context.push(AppRoutes.activeOrder(orderId)),
        ),
      ],
    );
  }
}

/// Saldo dompet di beranda — satu baris, dan satu-satunya jalan menuju dompet & top up.
class _WalletRow extends StatelessWidget {
  const _WalletRow({required this.balance, required this.onTap});

  final int? balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primaryLight,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                size: 18,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: AppSpacing.sm),
              const Expanded(
                child: Text(
                  'Saldo dompet',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              Text(
                balance == null ? 'Memuat…' : formatRupiah(balance!),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const Icon(Icons.chevron_right, size: 18, color: AppColors.primaryDark),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ajakan menyalakan Online — sekaligus satu-satunya tempat syarat saldonya dijelaskan.
///
/// Saldo kurang ditampilkan **sebelum** sakelarnya ditekan: kalau tidak, satu-satunya cara
/// driver tahu syaratnya adalah menekan tombol, ditolak server, lalu membaca snackbar.
class _OfflineHint extends StatelessWidget {
  const _OfflineHint({required this.balance, required this.minOnlineBalance});

  final int? balance;
  final int minOnlineBalance;

  @override
  Widget build(BuildContext context) {
    final current = balance;
    final belowMinimum = current != null && current < minOnlineBalance;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Kamu sedang Offline', style: AppTypography.sectionTitle),
        const SizedBox(height: AppSpacing.xs),
        Text(
          belowMinimum
              ? 'Saldo dompetmu ${formatRupiah(current)} — minimal '
                    '${formatRupiah(minOnlineBalance)} untuk Online. Top up dulu lewat '
                    'dompet di atas.'
              : 'Nyalakan Online untuk mulai menerima order. '
                    'Izin lokasi diperlukan untuk menemukan order terdekat.',
          style: AppTypography.supporting,
        ),
      ],
    );
  }
}

class _OffersSection extends StatelessWidget {
  const _OffersSection({
    required this.offers,
    required this.distanceUnit,
    required this.previews,
    required this.previewOrderId,
    required this.onRefresh,
    required this.onAccept,
    required this.onDecline,
    required this.onTogglePreview,
  });

  final OffersState offers;
  final DistanceUnit distanceUnit;
  final Map<String, OfferRoutePreview> previews;
  final String? previewOrderId;
  final VoidCallback onRefresh;
  final ValueChanged<DriverOffer> onAccept;
  final ValueChanged<DriverOffer> onDecline;
  final ValueChanged<String> onTogglePreview;

  @override
  Widget build(BuildContext context) {
    final list = offers.sortedByPickupDistance;
    // Kartu yang dipratinjau bisa saja sudah hilang (diambil driver lain) sementara pilihannya
    // masih tersimpan; banner-nya hanya muncul kalau kartunya memang masih ada.
    final previewOffer = previewOrderId == null ? null : offers.byId(previewOrderId!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                list.isEmpty ? 'Order di sekitarmu' : '${list.length} order di sekitar',
                style: AppTypography.sectionTitle,
              ),
            ),
            // Penanda koneksi feed: kalau putus, daftar berhenti bertambah — driver perlu tahu
            // itu keadaan sambungan, bukan "tidak ada order".
            _FeedIndicator(connection: offers.connection),
          ],
        ),
        if (previewOffer != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Row(
              children: [
                const Icon(Icons.alt_route, size: 13, color: AppColors.primaryDark),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Pratinjau rute penumpang · ${previewOffer.code}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.primaryDark),
                  ),
                ),
              ],
            ),
          ),

        const SizedBox(height: AppSpacing.sm),

        if (offers.loading && list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
          )
        else if (offers.errorMessage != null && list.isEmpty)
          ErrorState(message: offers.errorMessage!, onRetry: onRefresh)
        else if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: EmptyState(
              icon: Icons.search_off,
              title: 'Belum ada order di sekitar',
              message: 'Tetap Online dan bergerak ke area yang lebih ramai.',
            ),
          )
        else
          ConstrainedBox(
            // Tinggi dibatasi supaya panel tidak menutupi seluruh peta; kartu di dalamnya
            // tetap bisa digulir. Batasnya diberi ruang lebih supaya kartu lengkap dengan
            // baris hitung mundur tetap memuat tombol Terima tanpa tergulir sedikit.
            constraints: const BoxConstraints(maxHeight: 300),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final offer = list[index];
                return _OfferCard(
                  offer: offer,
                  distanceUnit: distanceUnit,
                  preview: previews[offer.id],
                  previewing: previewOrderId == offer.id,
                  accepting: offers.isAccepting(offer.id),
                  declining: offers.isDeclining(offer.id),
                  locked: offers.isBusy,
                  onAccept: () => onAccept(offer),
                  onDecline: () => onDecline(offer),
                  onTogglePreview: () => onTogglePreview(offer.id),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _FeedIndicator extends StatelessWidget {
  const _FeedIndicator({required this.connection});

  final RealtimeConnectionState connection;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (connection) {
      RealtimeConnectionState.connected => (AppColors.primary, 'Tersambung'),
      RealtimeConnectionState.connecting => (AppColors.warning, 'Menyambung'),
      RealtimeConnectionState.reconnecting => (AppColors.warning, 'Menyambung ulang'),
      RealtimeConnectionState.idle ||
      RealtimeConnectionState.disconnected => (AppColors.textSecondary, 'Terputus'),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(label, style: TextStyle(fontSize: 11, color: color)),
      ],
    );
  }
}

/// Kartu satu tawaran order.
///
/// Isinya hanya yang dikirim server untuk daftar tawaran: **nomor telepon penumpang tidak
/// ada di sini** dan tidak akan ada sampai order diterima (§5.4 — privasi), jadi kartunya
/// menampilkan nama saja.
class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.distanceUnit,
    required this.preview,
    required this.previewing,
    required this.accepting,
    required this.declining,
    required this.locked,
    required this.onAccept,
    required this.onDecline,
    required this.onTogglePreview,
  });

  final DriverOffer offer;
  final DistanceUnit distanceUnit;

  /// Pratinjau rute order ini; `null` = belum pernah diminta.
  final OfferRoutePreview? preview;
  final bool previewing;
  final bool accepting;
  final bool declining;
  final bool locked;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onTogglePreview;

  @override
  Widget build(BuildContext context) {
    final pickupDistance = offer.distanceToPickupMeters;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  offer.customerName ?? 'Penumpang',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                formatRupiah(offer.total),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${offer.code} · ${paymentMethodLabel(offer.paymentMethod)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          _AddressRow(icon: Icons.my_location, text: offer.pickup.address),
          const SizedBox(height: AppSpacing.xs),
          _AddressRow(icon: Icons.place, text: offer.drop.address),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Icon(Icons.near_me_outlined, size: 14, color: AppColors.textSecondary),
              const SizedBox(width: AppSpacing.xs),
              Text(
                pickupDistance == null
                    ? 'Jarak ke jemput belum diketahui'
                    : '${formatDistanceIn(distanceUnit, pickupDistance)} ke titik jemput',
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              const Spacer(),
              Text(
                '${formatDistanceIn(distanceUnit, offer.distanceMeters)} perjalanan',
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: AppButton(
                    label: previewing ? 'Tutup rute' : 'Lihat rute',
                    variant: AppButtonVariant.outlined,
                    icon: Icons.alt_route,
                    // Rute diambil sekali per kartu; selama permintaan pertama berjalan,
                    // tombolnya menahan diri supaya tidak memicu permintaan kedua.
                    loading: previewing && preview?.status == OfferRoutePreviewStatus.loading,
                    onPressed: locked ? null : onTogglePreview,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: AppButton(
                    label: 'Tolak',
                    // Bukan `ghost`: tombol ini harus terbaca sebagai tindakan yang bisa
                    // ditekan, bukan teks abu-abu yang tampak nonaktif justru saat aktif.
                    variant: AppButtonVariant.dangerOutlined,
                    icon: Icons.close,
                    loading: declining,
                    onPressed: locked ? null : onDecline,
                  ),
                ),
              ),
            ],
          ),
          // Hitung mundur tepat di atas tombol Terima: yang dibatasi jendela ini adalah
          // keputusan menerima, bukan tombol lain di kartu.
          if (offer.expiresAt != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _OfferCountdown(expiresAt: offer.expiresAt!),
          ],
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 42,
            child: AppButton(
              label: 'Terima',
              loading: accepting,
              onPressed: locked ? null : onAccept,
            ),
          ),
          if (previewing && preview?.status == OfferRoutePreviewStatus.unavailable) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Rute belum bisa digambar sekarang. Rincian tawaran tetap di atas.',
              style: AppTypography.supporting,
            ),
          ],
        ],
      ),
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            text.isEmpty ? 'Alamat tidak tersedia' : text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }
}

/// Hitung mundur jendela tawaran (mis. 15 detik) yang tampil tepat di atas tombol Terima.
///
/// Jamnya **lokal** dan hanya untuk tampilan: yang menentukan tawaran benar-benar habis adalah
/// server (alarm + event `order.removed`), bukan widget ini. Denyutnya lokal dan berhenti
/// sendiri saat kartunya dilepas, jadi tidak ada permintaan ke jaringan.
///
/// Panjang jendela diambil sekali saat kartu pertama muncul, lalu dipakai sebagai penyebut
/// bilah kemajuan. Server tidak mengirim panjangnya, dan mematok 15 detik di klien akan salah
/// begitu admin mengubahnya di dashboard — jadi yang dipakai adalah sisa waktu yang terlihat di
/// kartu ini, bukan angka yang disalin.
class _OfferCountdown extends StatefulWidget {
  const _OfferCountdown({required this.expiresAt});

  final DateTime expiresAt;

  @override
  State<_OfferCountdown> createState() => _OfferCountdownState();
}

class _OfferCountdownState extends State<_OfferCountdown> {
  /// Lima kali sedetik: cukup membuat bilahnya bergerak mulus tanpa animasi tambahan.
  static const Duration _tick = Duration(milliseconds: 200);

  Timer? _ticker;

  /// Penyebut bilah kemajuan untuk kartu ini (lihat catatan kelas).
  late Duration _window;

  @override
  void initState() {
    super.initState();
    _window = _windowOf(widget.expiresAt);

    // Timer dibuat di `initState`, **bukan** lewat `late final` yang hanya disentuh di
    // `dispose`: field `late` baru diinisialisasi saat pertama dibaca, sehingga timer yang
    // cuma dibaca saat dibuang tidak pernah berdetak dan angkanya membeku.
    _ticker = Timer.periodic(_tick, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _OfferCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Tawaran yang sama boleh datang lagi dengan `expires_at` baru; jendelanya harus dihitung
    // ulang, bukan memakai sisa waktu tawaran sebelumnya.
    if (oldWidget.expiresAt != widget.expiresAt) {
      _window = _windowOf(widget.expiresAt);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Duration _windowOf(DateTime expiresAt) {
    final remaining = expiresAt.difference(DateTime.now());

    return remaining.isNegative ? Duration.zero : remaining;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (OfferCountdownView.isExpired(expiresAt: widget.expiresAt, now: now)) {
      return const SizedBox.shrink();
    }

    final view = OfferCountdownView.from(
      expiresAt: widget.expiresAt,
      now: now,
      total: _window,
    );

    // Warna dan ikon ditentukan di sini — satu tempat untuk seluruh pemakaian kartu.
    final (color, icon) = switch (view.urgency) {
      OfferCountdownUrgency.calm => (AppColors.primaryDark, Icons.timer_outlined),
      OfferCountdownUrgency.soon => (AppColors.warning, Icons.timer_outlined),
      OfferCountdownUrgency.critical => (AppColors.error, Icons.timer),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                view.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
            if (view.hint != null)
              Text(
                view.hint!,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: view.fraction,
            minHeight: 4,
            backgroundColor: AppColors.border,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
