import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/maps/ride_map.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../cancellation/presentation/cancellation_sheet.dart';
import '../../chat/data/chat_data.dart';
import '../../order/data/order_tracking_data.dart';
import '../../rating/presentation/rating_card.dart';

/// Layar pelacakan: peta Leaflet + garis rute dari server + ikon motor yang
/// bergerak di posisi `progress.snapped`.
///
/// Sebelum `trip_started`, garis yang tampil adalah rute driver menuju titik jemput;
/// setelah pengantaran dimulai, server mengganti leg menjadi `trip` dan layar ini
/// menggambar rute bersama menuju tujuan (aturan di `docs/route_tracking_flow.md`).
class DriverTrackingScreen extends ConsumerWidget {
  const DriverTrackingScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(orderTrackingProvider(orderId));
    final order = state.order;
    final leg = state.leg ?? routeLegForStatus(state.status);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: RideMap(
              pickup: order?.pickup,
              destination: order?.drop,
              route: state.polyline,
              vehicle: state.vehicle,
              vehicleBearing: state.bearing,
              showVehiclePulse: true,
              // Saat pengantaran, rutenya sudah tetap: tanpa mode ikuti motor, kamera
              // berhenti bergerak dan ikon motor berjalan keluar layar.
              followVehicle: leg == RouteLeg.trip,
              // Beri ruang untuk kartu bawah supaya motor tidak tertutup.
              fitPadding: const EdgeInsets.fromLTRB(64, 150, 64, 340),
            ),
          ),

          // Judul leg rute. Tombol kembali ada **di dalam** bar ini (lihat [MapHeader]) —
          // sebelumnya ia lapisan terpisah yang menimpa judul.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: MapHeader(
              title: routeLegLabel(leg),
              subtitle: order?.code ?? orderId,
              leading: Icon(
                leg == RouteLeg.pickup ? AppIcons.myLocation : AppIcons.locationLabel,
                color: Colors.white,
                size: 18,
              ),
              onBack: () => context.go(AppRoutes.home),
            ),
          ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _TrackingBottomCard(state: state, orderId: orderId),
          ),
        ],
      ),
    );
  }
}

class _TrackingBottomCard extends ConsumerWidget {
  const _TrackingBottomCard({required this.state, required this.orderId});

  final OrderTrackingState state;
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driver = state.driver;
    final progress = state.progress;
    final order = state.order;
    final finished = state.isFinished;

    // Pesan driver yang belum dibaca (aturan `docs/chat_api.md` §4.5); direset otomatis
    // begitu layar chat dibuka.
    final unreadChat = ref.watch(unreadChatProvider(orderId));

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -4))],
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        MediaQuery.of(context).padding.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Progres perjalanan. Warnanya bergerak (AnimatedContainer) dan teksnya
          // crossfade — label/ETA berubah berkala supaya tidak "loncat" (§5.2 redesain).
          AnimatedContainer(
            duration: AppMotion.of(context, AppDuration.fast),
            curve: AppCurve.standard,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: finished ? AppColors.primaryLight : AppColors.primary,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: CrossfadeText(
              _progressLabel(state),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: finished ? AppColors.primaryDark : Colors.white,
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          if (driver != null)
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(AppIcons.bike, color: AppColors.primary, size: 28),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        driver.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        driver.phone.isEmpty ? 'Driver Connect' : driver.phone,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      // Penilaian driver: rata-rata + jumlah. Tidak ada angka bawaan —
                      // tanpa penilaian, teksnya jujur "Belum ada penilaian".
                      if (driver.rating == null)
                        const Text(
                          'Belum ada penilaian',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        )
                      else
                        Row(
                          children: [
                            const Icon(AppIcons.starFilled, size: 14, color: AppColors.warning),
                            const SizedBox(width: 3),
                            Text(
                              '${formatRating(driver.rating!)} • ${driver.ratingCount} penilaian',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      driver.vehicleType.isEmpty
                          ? 'Motor'
                          : driver.vehicleType[0].toUpperCase() +
                                driver.vehicleType.substring(1),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      driver.plateNumber,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),

          if (order != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.pickup.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          order.drop.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    formatRupiah(order.total),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (progress != null && !finished) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                const Icon(AppIcons.route, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: AppSpacing.xs),
                CrossfadeText(
                  'Sisa ${formatDistance(progress.remainingMeters)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(width: AppSpacing.md),
                const Icon(AppIcons.timer, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: AppSpacing.xs),
                CrossfadeText(
                  'Sampai tujuan ${formatEta(progress.etaSeconds)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ],

          if (state.errorMessage != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.errorMessage!,
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ],

          const SizedBox(height: AppSpacing.lg),

          if (finished) ...[
            // Penilaian hanya untuk order `completed`, bukan `cancelled` — `isFinished`
            // mencakup keduanya, jadi syaratnya dipersempit di sini (aturan D6).
            if (state.status == OrderStatus.completed) ...[
              RatingCard(orderId: orderId, initialRating: order?.rating),
              const SizedBox(height: AppSpacing.md),
            ],
            AppButton(
              label: 'Selesai',
              onPressed: () => context.go(AppRoutes.home),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Hubungi',
                    variant: AppButtonVariant.outlined,
                    icon: AppIcons.phone,
                    onPressed: () => _notImplemented(context),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AppButton(
                    label: 'Chat',
                    icon: AppIcons.chatBubble,
                    badgeCount: unreadChat,
                    // Halaman di atas pelacakan: peta & status tetap hidup di belakang, dan
                    // kanal order-nya sama dengan yang dipakai layar chat.
                    onPressed: () => context.push(AppRoutes.orderChat(orderId)),
                  ),
                ),
              ],
            ),

          // `state.canCancel`, bukan `order?.canCancel` mentah: flag dari snapshot lama
          // masih `true` setelah pengantaran dimulai (lihat [customerCanCancel]).
          if (state.canCancel) ...[
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => CancellationSheet(orderId: orderId),
              ),
              child: const Text(
                'Batalkan pesanan',
                style: TextStyle(color: AppColors.error),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _progressLabel(OrderTrackingState state) {
    if (state.status == OrderStatus.completed) return 'Perjalanan selesai';
    if (state.status == OrderStatus.cancelled) return 'Pesanan dibatalkan';

    switch (state.leg ?? routeLegForStatus(state.status)) {
      case RouteLeg.pickup:
        final eta = state.etaSeconds;
        return eta > 0 ? 'Driver tiba dalam ${formatEta(eta)}' : 'Driver sedang menuju lokasimu';
      case RouteLeg.trip:
        final eta = state.etaSeconds;
        return eta > 0 ? 'Sampai tujuan dalam ${formatEta(eta)}' : 'Perjalanan menuju tujuan';
    }
  }

  /// **Telepon** belum punya endpoint di API — percakapan teks sudah pindah ke
  /// [ChatScreen], tapi nomor driver belum boleh dibuka lewat endpoint selain order
  /// (catatan privasi di `docs/chat_api.md` §8), jadi tombol ini masih placeholder.
  void _notImplemented(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Panggilan telepon belum tersedia di API')),
    );
  }
}
