import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/router/app_router.dart';
import '../../../core/location/location_service.dart';
import '../../../core/maps/ride_map.dart';
import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../chat/data/chat_data.dart';
import '../../settings/data/settings_data.dart';
import '../data/active_order_data.dart';
import '../data/route_map_content.dart';

/// Order aktif driver — satu rute untuk tiga fase (jemput, menunggu, antar).
///
/// Layarnya **tidak menyimpan fase sendiri**: yang tampil selalu `state.nextAction` yang
/// dihitung dari status server. Jadi kalau admin mengubah sesuatu dari dashboard sementara
/// layar ini terbuka, tombolnya ikut berubah tanpa driver perlu menutup dan membuka lagi.
class ActiveOrderScreen extends ConsumerWidget {
  const ActiveOrderScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activeOrderProvider(orderId));
    final order = state.order;
    final leg = state.leg ?? routeLegForStatus(state.status);
    final current = ref.watch(currentLocationProvider).valueOrNull?.coordinates;

    // Isi peta memakai aturan yang sama dengan beranda: perjalanan yang sudah berakhir tidak
    // menyisakan garis terakhir maupun ikon motor yang berhenti di titik akhir — peta kembali
    // hanya menandai posisi driver.
    final mapContent = routeMapContent(activeOrder: state, previewOffer: null, preview: null);

    ref.listen(activeOrderProvider(orderId), (_, next) {
      final notice = next.notice;
      if (notice == null) return;

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
      ref.read(activeOrderProvider(orderId).notifier).dismissNotice();
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: RideMap(
              pickup: mapContent.pickup,
              destination: mapContent.destination,
              route: mapContent.route,
              vehicle: mapContent.vehicle,
              vehicleBearing: mapContent.vehicleBearing,
              showVehiclePulse: true,
              currentLocation: current == null
                  ? null
                  : LatLng(current.latitude, current.longitude),
              // Mengantar penumpang: geometri leg `trip` sudah dibekukan, jadi kamera yang
              // harus mengikuti motor — kalau tidak, ikon berjalan keluar layar. Setelah
              // perjalanan berakhir tidak ada lagi yang diikuti, dan peta kembali memusatkan
              // diri ke posisi driver.
              followVehicle: leg == RouteLeg.trip && mapContent.hasContent,
              fitPadding: const EdgeInsets.fromLTRB(64, 150, 64, 360),
            ),
          ),

          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: MapHeader(
              title: routeLegLabel(leg),
              subtitle: order?.code ?? orderId,
              leading: Icon(
                leg == RouteLeg.pickup ? Icons.my_location : Icons.place,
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
            child: _OrderBottomCard(state: state, orderId: orderId),
          ),
        ],
      ),
    );
  }
}

class _OrderBottomCard extends ConsumerWidget {
  const _OrderBottomCard({required this.state, required this.orderId});

  final ActiveOrderState state;
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = state.order;
    final customer = order?.customer;
    // Nomor telepon penumpang baru terisi setelah order ditugaskan (§5.4), jadi kartunya
    // harus tetap rapi saat server belum mengirimkannya.
    final customerPhone = customer?.phone ?? '';
    final finished = state.isFinished;
    final distanceUnit = ref.watch(settingsProvider).distanceUnit;

    // Pesan penumpang yang belum dibaca (aturan `docs/chat_api.md` §4.5); direset begitu
    // layar chat dibuka.
    final unreadChat = ref.watch(unreadChatProvider(orderId));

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

          Row(
            children: [
              OrderStatusBadge(status: state.status),
              const Spacer(),
              if (!finished && state.progress != null)
                Text(
                  'Sisa ${formatDistanceIn(distanceUnit, state.remainingMeters)} · '
                  '${formatEta(state.etaSeconds)}',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          if (state.loading && order == null)
            const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          else if (order == null)
            ErrorState(
              message: state.errorMessage ?? 'Order tidak bisa dimuat',
              onRetry: () => ref.read(activeOrderProvider(orderId).notifier).refresh(),
            )
          else ...[
            // Nomor telepon penumpang hanya ada setelah order ditugaskan ke driver ini —
            // itu sebabnya kartu ini menampilkannya, sedangkan kartu tawaran tidak (§5.4).
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.person, color: AppColors.primary, size: 22),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer?.name ?? 'Penumpang',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        customerPhone.isEmpty ? 'Nomor belum tersedia' : customerPhone,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatRupiah(order.total),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.md),

            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                children: [
                  _AddressRow(icon: Icons.my_location, label: 'Jemput', text: order.pickup.address),
                  const SizedBox(height: AppSpacing.sm),
                  _AddressRow(icon: Icons.place, label: 'Tujuan', text: order.drop.address),
                ],
              ),
            ),

            if (finished) ...[
              const SizedBox(height: AppSpacing.md),
              _SummaryPanel(order: order),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: 'Order berikutnya',
                onPressed: () => context.go(AppRoutes.home),
              ),
            ] else ...[
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Chat',
                      variant: AppButtonVariant.outlined,
                      icon: Icons.chat,
                      badgeCount: unreadChat,
                      // Halaman di atas order aktif: peta & status tetap hidup di belakang,
                      // dan kanal order-nya sama dengan yang dipakai layar ini.
                      onPressed: () => context.push(AppRoutes.orderChat(orderId)),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      label: state.nextAction?.label ?? 'Menunggu order',
                      loading: state.isBusy,
                      onPressed: state.nextAction == null
                          ? null
                          : () => ref
                                .read(activeOrderProvider(orderId).notifier)
                                .act(state.nextAction!),
                    ),
                  ),
                ],
              ),
              if (state.nextAction != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(state.nextAction!.hint, style: AppTypography.supporting),
              ],
            ],

            if (state.errorMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                state.errorMessage!,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({required this.order});

  final ApiOrder order;

  @override
  Widget build(BuildContext context) {
    final discount = order.discount;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ringkasan perjalanan',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _SummaryRow(label: 'Tarif', value: formatRupiah(order.fare)),
          if (discount > 0)
            _SummaryRow(label: 'Diskon', value: '- ${formatRupiah(discount)}'),
          _SummaryRow(
            label: 'Total',
            value: formatRupiah(order.total),
            emphasize: true,
          ),
          _SummaryRow(
            label: 'Pembayaran',
            value: switch (order.paymentMethod) {
              'cash' => 'Tunai — tagih ke penumpang',
              'midtrans' => 'Midtrans — sudah dibayar',
              _ => 'ConnectPay — sudah terdebit',
            },
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.emphasize = false});

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: emphasize ? 14 : 12,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.icon, required this.label, required this.text});

  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              Text(
                text.isEmpty ? 'Alamat tidak tersedia' : text,
                style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
