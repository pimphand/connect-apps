import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/models/api_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../settings/data/settings_data.dart';
import '../data/history_data.dart';

/// Riwayat perjalanan driver (§10.5): filter, daftar berkartu, dan gulir tak berujung.
///
/// Layar ini tidak menghitung apa pun sendiri — isinya apa yang dikirim
/// `GET /api/v1/driver/orders`, termasuk apakah masih ada halaman berikutnya (`has_more`).
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  /// Memuat halaman berikutnya **hanya** saat pengguna mendekati ujung daftar — bukan timer,
  /// dan bukan pada setiap frame (lihat aturan §5.3).
  void _onScroll() {
    if (!_scroll.hasClients) return;

    final remaining = _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining > 320) return;

    ref.read(historyProvider.notifier).loadMore();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(historyProvider);
    final distanceUnit = ref.watch(settingsProvider).distanceUnit;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Riwayat'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                for (final filter in HistoryFilter.values) ...[
                  _FilterChip(
                    filter: filter,
                    selected: state.filter == filter,
                    onSelected: () =>
                        ref.read(historyProvider.notifier).setFilter(filter),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(historyProvider.notifier).refresh(),
        child: _body(state, distanceUnit),
      ),
    );
  }

  Widget _body(HistoryState state, DistanceUnit distanceUnit) {
    if (state.loading && state.orders.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    }

    if (state.orders.isEmpty) {
      if (state.errorMessage != null) {
        // `ListView` supaya RefreshIndicator tetap bisa ditarik saat daftar kosong.
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.5,
              child: ErrorState(
                message: state.errorMessage!,
                onRetry: () => ref.read(historyProvider.notifier).refresh(),
              ),
            ),
          ],
        );
      }

      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.5,
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              title: state.filter == HistoryFilter.all
                  ? 'Belum ada perjalanan'
                  : 'Tidak ada perjalanan ${state.filter.label.toLowerCase()}',
              message: state.filter == HistoryFilter.all
                  ? 'Perjalanan yang kamu selesaikan akan muncul di sini beserta rinciannya.'
                  : null,
            ),
          ),
        ],
      );
    }

    final orders = state.orders;
    // Satu baris ekstra di ujung bawah untuk spinner halaman berikutnya atau pesan kegagalan.
    final showFooter = state.hasMore || state.loadingMore || state.errorMessage != null;

    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      itemCount: orders.length + (showFooter ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) {
        if (index >= orders.length) {
          if (state.loadingMore) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
            );
          }

          final message = state.errorMessage;
          if (message != null) {
            return Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Column(
                children: [
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: AppColors.error),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton(
                    label: 'Coba lagi',
                    variant: AppButtonVariant.outlined,
                    onPressed: () => ref.read(historyProvider.notifier).loadMore(),
                  ),
                ],
              ),
            );
          }

          return const SizedBox(height: AppSpacing.lg);
        }

        return _HistoryCard(order: orders[index], distanceUnit: distanceUnit);
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.filter,
    required this.selected,
    required this.onSelected,
  });

  final HistoryFilter filter;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(filter.label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? Colors.white : AppColors.textPrimary,
      ),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
    );
  }
}

/// Satu perjalanan di daftar riwayat: kode + tanggal, rute, total, dan status.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.order, required this.distanceUnit});

  final ApiOrder order;
  final DistanceUnit distanceUnit;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push(AppRoutes.historyDetail(order.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.code,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              OrderStatusBadge(status: order.status),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            formatDateTime(order.createdAt),
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          _RouteRow(
            icon: Icons.my_location,
            text: order.pickup.address,
          ),
          const SizedBox(height: AppSpacing.xs),
          _RouteRow(icon: Icons.place, text: order.drop.address),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Text(
                formatDistanceIn(distanceUnit, order.distanceMeters),
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              const Spacer(),
              Text(
                formatRupiah(order.total),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({required this.icon, required this.text});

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
