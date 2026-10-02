import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/models/customer_wallet_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../data/wallet_data.dart';
import 'topup_detail_sheet.dart';
import 'topup_status_badge.dart';

/// Riwayat saldo ConnectPay: isi saldo dan mutasinya.
///
/// Dua pertanyaan berbeda dijawab di sini dan keduanya sengaja tidak digabung dalam satu
/// daftar: tab **Isi saldo** menjawab \"isi saldo saya yang mana yang sudah masuk?\" (niat top
/// up, termasuk yang masih menunggu), sedangkan tab **Mutasi** menjawab \"kok saldo saya
/// berubah?\" (setiap perubahan saldo: pembayaran perjalanan, pengembalian dana, penyesuaian).
/// Halaman dibaca **sekali saat tabnya dibuka**, lalu disegarkan hanya sebagai reaksi atas
/// tindakan pengguna (tarik-untuk-menyegarkan, memuat halaman berikutnya) — tanpa timer
/// pembaca berkala (§5.3).
class TopUpHistoryScreen extends ConsumerStatefulWidget {
  const TopUpHistoryScreen({super.key});

  @override
  ConsumerState<TopUpHistoryScreen> createState() => _TopUpHistoryScreenState();
}

class _TopUpHistoryScreenState extends ConsumerState<TopUpHistoryScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Kembali ke depan: periksa sekali lagi. Bisa jadi admin baru menyetujui pembayaran saat
  /// aplikasi di latar belakang, dan itu tidak punya cara lain untuk sampai ke layar ini.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(topUpHistoryProvider.notifier).refresh());
      unawaited(ref.read(walletLedgerProvider.notifier).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Riwayat saldo'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Isi saldo'),
              Tab(text: 'Mutasi'),
            ],
          ),
        ),
        body: const SafeArea(
          child: TabBarView(
            children: [_TopUpList(), _LedgerList()],
          ),
        ),
      ),
    );
  }
}

/// Tab \"Isi saldo\": niat top up beserta status dan waktunya.
class _TopUpList extends ConsumerWidget {
  const _TopUpList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(topUpHistoryProvider);

    if (state.items.isEmpty) {
      if (state.loading) return const Center(child: CircularProgressIndicator());

      if (state.errorMessage != null) {
        return ErrorState(
          message: state.errorMessage!,
          onRetry: () => ref.read(topUpHistoryProvider.notifier).refresh(),
        );
      }

      return const EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Belum ada riwayat isi saldo',
        message: 'Isi saldo ConnectPay-mu, lalu riwayatnya muncul di sini.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(topUpHistoryProvider.notifier).refresh(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: state.items.length + (state.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (context, index) {
          if (index == state.items.length) return _loadMore(ref, state.loadingOlder);
          return _HistoryTile(intent: state.items[index]);
        },
      ),
    );
  }

  Widget _loadMore(WidgetRef ref, bool loading) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: AppButton(
        label: 'Muat lebih banyak',
        variant: AppButtonVariant.outlined,
        loading: loading,
        onPressed: loading ? null : () => ref.read(topUpHistoryProvider.notifier).loadOlder(),
      ),
    );
  }
}

/// Tab \"Mutasi\": setiap perubahan saldo, terbaru dulu.
class _LedgerList extends ConsumerWidget {
  const _LedgerList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(walletLedgerProvider);

    if (state.entries.isEmpty) {
      if (state.loading) return const Center(child: CircularProgressIndicator());

      if (state.errorMessage != null) {
        return ErrorState(
          message: state.errorMessage!,
          onRetry: () => ref.read(walletLedgerProvider.notifier).refresh(),
        );
      }

      return const EmptyState(
        icon: Icons.swap_vert_outlined,
        title: 'Belum ada mutasi saldo',
        message: 'Setiap perubahan saldo ConnectPay-mu tercatat di sini.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(walletLedgerProvider.notifier).refresh(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: state.entries.length + (state.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          if (index == state.entries.length) {
            return Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: AppButton(
                label: 'Muat mutasi lama',
                variant: AppButtonVariant.outlined,
                loading: state.loadingOlder,
                onPressed: state.loadingOlder
                    ? null
                    : () => ref.read(walletLedgerProvider.notifier).loadOlder(),
              ),
            );
          }

          return _LedgerTile(entry: state.entries[index]);
        },
      ),
    );
  }
}

/// Satu baris riwayat isi saldo: nominal sebagai hal utama, status & waktu sebagai penjelasnya.
///
/// Barisnya disentuh untuk membuka rinciannya — ditandai tanda panah di ujung kanan supaya
/// bisa dibuka itu terlihat, bukan tersembunyi.
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.intent});

  final CustomerTopUpIntent intent;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => showTopUpDetailSheet(context, intent),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatRupiah(intent.amount),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  formatDateTime(intent.paidAt ?? intent.createdAt),
                  style: AppTypography.supporting,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TopUpStatusBadge(status: intent.status),
              const SizedBox(height: AppSpacing.xs),
              const Icon(Icons.chevron_right, size: 18, color: AppColors.textSecondary),
            ],
          ),
        ],
      ),
    );
  }
}

/// Satu baris mutasi: alasan, waktu, dan saldo setelahnya.
///
/// Arah mutasinya dibaca dari ikon dan warna, bukan dari kalimat; `balanceAfter` ikut karena
/// pertanyaan berikutnya selalu \"kalau begitu saldonya jadi berapa?\".
///
/// Baris yang menyebut sebuah order (`ref_order_id` terisi — pembayaran perjalanan atau
/// pengembalian dana) bisa disentuh untuk membuka pesanan itu. Pertanyaan yang muncul setelah
/// membaca mutasi hampir selalu \"perjalanan yang mana?\", dan nomor order di layar ini tidak
/// berarti apa-apa bagi penumpang. Baris tanpa order (isi saldo, penyesuaian admin) tidak
/// diberi tanda panah karena memang tidak ada yang bisa dibuka.
class _LedgerTile extends StatelessWidget {
  const _LedgerTile({required this.entry});

  final CustomerWalletEntry entry;

  @override
  Widget build(BuildContext context) {
    final positive = entry.delta >= 0;
    final color = positive ? AppColors.primaryDark : AppColors.textPrimary;
    final orderId = entry.refOrderId;

    return AppCard(
      onTap: orderId == null
          ? null
          : () => context.push(AppRoutes.activityDetail(orderId)),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: positive ? AppColors.primaryLight : AppColors.background,
              shape: BoxShape.circle,
            ),
            child: Icon(
              positive ? Icons.arrow_downward : Icons.arrow_upward,
              size: 16,
              color: positive ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customerLedgerReasonLabel(entry.reason),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatDateTime(entry.createdAt)} · saldo ${formatRupiah(entry.balanceAfter)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            positive
                ? '+${formatRupiah(entry.delta)}'
                : '-${formatRupiah(entry.delta.abs())}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color),
          ),
          if (orderId != null) ...[
            const SizedBox(width: AppSpacing.xs),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.textSecondary),
          ],
        ],
      ),
    );
  }
}
