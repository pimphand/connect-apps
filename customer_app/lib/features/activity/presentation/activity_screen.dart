import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/repositories/booking_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';

enum ActivityFilter { all, ongoing, completed, cancelled }

/// Riwayat pesanan penumpang (`GET /api/v1/orders`, terbaru lebih dulu).
final orderHistoryProvider = FutureProvider.autoDispose<ApiPage<ApiOrder>>((ref) {
  return ref.watch(bookingRepositoryProvider).getOrderHistory(limit: 50);
});

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 4, vsync: this);

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(orderHistoryProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Aktivitas'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Semua'),
            Tab(text: 'Berlangsung'),
            Tab(text: 'Selesai'),
            Tab(text: 'Dibatalkan'),
          ],
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
        ),
      ),
      body: history.when(
        // Rangkaian skeleton (bukan spinner) — pengguna melihat bentuk daftar yang akan
        // muncul, lihat docs/customer_app_redesign.md §5.2.
        loading: () => const AppListSkeleton(),
        error: (error, _) => ErrorState(
          message: error is ApiException ? error.message : 'Gagal memuat riwayat',
          onRetry: () => ref.invalidate(orderHistoryProvider),
        ),
        data: (page) => TabBarView(
          controller: _tabController,
          children: [
            _OrderList(orders: page.items, onRefresh: _refresh),
            _OrderList(orders: _filter(page.items, ActivityFilter.ongoing), onRefresh: _refresh),
            _OrderList(orders: _filter(page.items, ActivityFilter.completed), onRefresh: _refresh),
            _OrderList(orders: _filter(page.items, ActivityFilter.cancelled), onRefresh: _refresh),
          ],
        ),
      ),
    );
  }

  Future<void> _refresh() => ref.refresh(orderHistoryProvider.future);

  List<ApiOrder> _filter(List<ApiOrder> orders, ActivityFilter filter) {
    switch (filter) {
      case ActivityFilter.all:
        return orders;
      case ActivityFilter.ongoing:
        return orders
            .where((order) => order.status != OrderStatus.completed && order.status != OrderStatus.cancelled)
            .toList(growable: false);
      case ActivityFilter.completed:
        return orders.where((order) => order.status == OrderStatus.completed).toList(growable: false);
      case ActivityFilter.cancelled:
        return orders.where((order) => order.status == OrderStatus.cancelled).toList(growable: false);
    }
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.orders, required this.onRefresh});

  final List<ApiOrder> orders;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            EmptyState(
              icon: AppIcons.activity,
              title: 'Belum ada aktivitas',
              message: 'Riwayat pesananmu akan muncul di sini',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: orders.length,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          // Enam kartu pertama masuk berjenjang (maks 6, jeda 30 ms — §5.2);
          // sisanya tampil langsung supaya guliran panjang tidak menunggu animasi.
          child: index < 6
              ? EnterIn(
                  delay: Duration(milliseconds: 30 * index),
                  child: _OrderCard(order: orders[index]),
                )
              : _OrderCard(order: orders[index]),
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final ApiOrder order;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: () => context.push(AppRoutes.activityDetail(order.id)),
      child: Container(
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
            Row(
              children: [
                Text(
                  switch (order.serviceType) {
                    'motor' => 'Connect Motor',
                    'car' => 'Connect Mobil',
                    _ => 'Connect Ojek',
                  },
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                OrderStatusBadge(status: order.status),
              ],
            ),

            const SizedBox(height: AppSpacing.xs),

            Text(
              '${order.code} · ${formatDateTime(order.createdAt)}',
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),

            const SizedBox(height: AppSpacing.md),

            Row(
              children: [
                Column(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.textSecondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Container(width: 1, height: 20, color: AppColors.border),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: AppSpacing.md),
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
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        order.drop.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.md),

            Row(
              children: [
                Text(
                  paymentMethodLabel(order.paymentMethod),
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const Spacer(),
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
          ],
        ),
      ),
    );
  }
}
