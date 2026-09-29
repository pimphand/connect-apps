import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/maps/ride_map.dart';
import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../cancellation/presentation/cancellation_sheet.dart';
import '../data/order_tracking_data.dart';

/// Layar "mencari driver".
///
/// Semua data berasal dari `orderTrackingProvider`: snapshot `track` + peristiwa
/// kanal WebSocket. Begitu driver meng-ACC order, layar ini digantikan layar
/// pelacakan tanpa perlu menekan apa pun.
class SearchingDriverScreen extends ConsumerStatefulWidget {
  const SearchingDriverScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<SearchingDriverScreen> createState() => _SearchingDriverScreenState();
}

class _SearchingDriverScreenState extends ConsumerState<SearchingDriverScreen> {
  bool _navigated = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(orderTrackingProvider(widget.orderId));

    // Driver menerima order → lanjut otomatis ke peta pelacakan.
    if (!_navigated &&
        (state.status == OrderStatus.driverAssigned ||
            state.status == OrderStatus.driverArriving ||
            state.status == OrderStatus.driverArrived)) {
      _navigated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pushReplacement(AppRoutes.orderDriver(widget.orderId));
      });
    }

    final searching = state.status == OrderStatus.pending ||
        state.status == OrderStatus.searchingDriver;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: RideMap(
              pickup: state.order?.pickup,
              destination: state.order?.drop,
              route: state.polyline,
              fitPadding: const EdgeInsets.fromLTRB(56, 140, 56, 300),
            ),
          ),

          // Status bar
          Positioned(
            top: MediaQuery.of(context).padding.top,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              color: searching ? AppColors.warning : AppColors.primary,
              child: Row(
                children: [
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          searching ? 'MENCARI DRIVER' : 'DRIVER DITEMUKAN',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          state.order?.code ?? widget.orderId,
                          style: const TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  RealtimeBadge(connection: state.connection),
                ],
              ),
            ),
          ),

          Positioned(
            top: MediaQuery.of(context).padding.top + AppSpacing.md,
            left: AppSpacing.lg,
            child: MapFloatingButton(
              icon: Icons.arrow_back,
              onPressed: () => context.go(AppRoutes.home),
            ),
          ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -4)),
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

                  Text(
                    searching ? 'Mencari driver terdekat' : 'Driver sedang menuju lokasimu',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    searching
                        ? 'Order ditawarkan ke driver di sekitar kamu.\n'
                              'Kalau belum ada yang menerima, pencarian dilanjutkan sendiri.'
                        : 'Pantau posisi driver di peta sampai dia tiba.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.lg),

                  if (state.order != null) _OrderSummary(order: state.order!),

                  if (state.errorMessage != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      state.errorMessage!,
                      style: const TextStyle(fontSize: 12, color: AppColors.error),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.lg),

                  if (state.order?.canCancel ?? true)
                    AppButton(
                      label: 'Batalkan',
                      variant: AppButtonVariant.outlined,
                      loading: state.cancelling,
                      onPressed: () => _openCancellation(context),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openCancellation(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CancellationSheet(orderId: widget.orderId),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary({required this.order});

  final ApiOrder order;

  @override
  Widget build(BuildContext context) {
    return Container(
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
    );
  }
}
