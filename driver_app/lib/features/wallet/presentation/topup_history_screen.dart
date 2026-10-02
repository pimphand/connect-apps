import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/driver_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../data/wallet_data.dart';
import 'topup_detail_sheet.dart';
import 'topup_status_badge.dart';

/// Riwayat top up saldo driver.
///
/// Menjawab \"top up saya yang mana yang sudah masuk?\": daftar niat top up milik driver
/// beserta status dan waktunya. Halaman dibaca **sekali saat layar dibuka**, lalu disegarkan
/// hanya sebagai reaksi atas tindakan pengguna (tarik-untuk-menyegarkan, membuka halaman
/// berikutnya) — sama seperti layar daftar lain, tanpa timer pembaca berkala (§5.3).
///
/// Berbeda dari layar Dompet, yang memuat **mutasi** saldo (setiap perubahan, termasuk
/// penghasilan dan biaya layanan). Di sini hanya top up, dengan status tagihannya.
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(topUpHistoryProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Riwayat top up')),
      body: SafeArea(child: _body(state)),
    );
  }

  Widget _body(TopUpHistoryState state) {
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
        title: 'Belum ada riwayat top up',
        message: 'Top up saldo dompetmu, lalu riwayatnya muncul di sini.',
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
          if (index == state.items.length) {
            return Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: AppButton(
                label: 'Muat lebih banyak',
                variant: AppButtonVariant.outlined,
                loading: state.loadingOlder,
                onPressed: state.loadingOlder
                    ? null
                    : () => ref.read(topUpHistoryProvider.notifier).loadOlder(),
              ),
            );
          }

          return _HistoryTile(intent: state.items[index]);
        },
      ),
    );
  }
}

/// Satu baris riwayat: nominal sebagai hal utama, status & waktu sebagai penjelasnya.
///
/// Barisnya disentuh untuk membuka rinciannya — ditandai tanda panah di ujung kanan supaya
/// bisa dibuka itu terlihat, bukan tersembunyi.
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.intent});

  final DriverTopUpIntent intent;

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
