import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/maps/ride_map.dart';
import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/repositories/booking_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../cancellation/presentation/cancellation_sheet.dart';
import '../../order/data/order_tracking_data.dart';

/// Geometri rute untuk peta detail; kegagalan tidak memblokir layar.
final orderRouteProvider = FutureProvider.autoDispose.family<List<ApiRoutePoint>, String>((
  ref,
  orderId,
) async {
  try {
    final route = await ref.watch(bookingRepositoryProvider).getOrderRoute(orderId);
    return route.polyline;
  } on ApiException {
    return const [];
  }
});

/// Detail satu pesanan: peta, rincian biaya, dan linimasa status.
class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(orderDetailProvider(orderId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Detail Pesanan'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(orderDetailProvider(orderId));
              ref.invalidate(orderRouteProvider(orderId));
            },
          ),
        ],
      ),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorState(
          message: error is ApiException ? error.message : 'Gagal memuat pesanan',
          onRetry: () => ref.invalidate(orderDetailProvider(orderId)),
        ),
        data: (order) => _OrderDetailBody(order: order),
      ),
    );
  }
}

class _OrderDetailBody extends ConsumerWidget {
  const _OrderDetailBody({required this.order});

  final ApiOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final route = ref.watch(orderRouteProvider(order.id)).valueOrNull ?? const <ApiRoutePoint>[];
    final ongoing = order.status != OrderStatus.completed && order.status != OrderStatus.cancelled;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        // Peta rute (Leaflet) — titik jemput, tujuan, dan garis rute tersimpan.
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: 220,
            child: RideMap(
              pickup: order.pickup,
              destination: order.drop,
              route: route,
              interactive: true,
              fitPadding: const EdgeInsets.all(40),
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.lg),

        Row(
          children: [
            OrderStatusBadge(status: order.status),
            const Spacer(),
            Text(
              order.code,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.lg),

        _Section(
          title: 'Rute',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RouteRow(label: 'Jemput', address: order.pickup.address, color: AppColors.primary),
              const SizedBox(height: AppSpacing.sm),
              _RouteRow(label: 'Tujuan', address: order.drop.address, color: AppColors.error),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Jarak ${formatDistance(order.distanceMeters)}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.md),

        _Section(
          title: 'Pembayaran',
          child: Column(
            children: [
              _FareRow(label: 'Tarif', value: order.fare),
              if (order.discount > 0) _FareRow(label: 'Diskon', value: -order.discount),
              if (order.voucherCode != null)
                _FareRow(label: 'Voucher', value: 0, trailing: order.voucherCode!),
              const Divider(height: AppSpacing.lg),
              _FareRow(
                label: order.paymentMethod == 'cash' ? 'Tunai' : 'ConnectPay',
                value: order.total,
                bold: true,
              ),
            ],
          ),
        ),

        if (order.cancel != null) ...[
          const SizedBox(height: AppSpacing.md),
          _Section(
            title: 'Pembatalan',
            child: Text(
              order.cancel!.reason ?? 'Dibatalkan',
              style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
            ),
          ),
        ],

        if (order.timeline.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          _Section(
            title: 'Linimasa',
            child: Column(
              children: order.timeline
                  .map(
                    (event) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            margin: const EdgeInsets.only(top: 5),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _eventLabel(event),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${event.actorType} · ${formatDateTime(event.createdAt)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        ],

        const SizedBox(height: AppSpacing.xl),

        if (ongoing)
          AppButton(
            label: 'Lacak driver',
            icon: Icons.navigation,
            onPressed: () => context.push(AppRoutes.orderDriver(order.id)),
          ),

        // Flag dari server digabung statusnya: layar ini memegang satu snapshot, jadi
        // pembatalan yang dibuka lama bisa memakai `can_cancel` dari sebelum perjalanan
        // berjalan (lihat `customerCanCancel`).
        if (order.canCancel && customerCanCancel(order.status)) ...[
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Batalkan pesanan',
            variant: AppButtonVariant.outlined,
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (context) => CancellationSheet(orderId: order.id),
            ),
          ),
        ],
      ],
    );
  }

  static String _eventLabel(ApiOrderEvent event) {
    final label = switch (event.toStatus) {
      OrderStatus.pending => 'Pesanan dibuat',
      OrderStatus.searchingDriver => 'Mencari driver',
      OrderStatus.driverAssigned => 'Driver menerima pesanan',
      OrderStatus.driverArriving => 'Driver menuju titik jemput',
      OrderStatus.driverArrived => 'Driver tiba di titik jemput',
      OrderStatus.tripStarted => 'Perjalanan dimulai',
      OrderStatus.completed => 'Perjalanan selesai',
      OrderStatus.cancelled => 'Pesanan dibatalkan',
    };

    return label;
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.subtle,
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.sectionTitle),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({required this.label, required this.address, required this.color});

  final String label;
  final String address;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 4),
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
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
              Text(
                address,
                style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FareRow extends StatelessWidget {
  const _FareRow({
    required this.label,
    required this.value,
    this.trailing,
    this.bold = false,
  });

  final String label;
  final int value;
  final String? trailing;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 14 : 12,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      color: AppColors.textPrimary,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 14 : 12,
              color: bold ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
          const Spacer(),
          Text(
            trailing ?? (value < 0 ? '-${formatRupiah(-value)}' : formatRupiah(value)),
            style: style,
          ),
        ],
      ),
    );
  }
}
