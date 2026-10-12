import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/repositories/booking_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';

/// Voucher yang bisa dipakai penumpang ini (`GET /api/v1/vouchers/available`).
final availableVouchersProvider = FutureProvider.autoDispose<List<ApiVoucher>>((
  ref,
) {
  return ref.watch(bookingRepositoryProvider).getAvailableVouchers();
});

class PromoScreen extends ConsumerWidget {
  const PromoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vouchers = ref.watch(availableVouchersProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Promo')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(availableVouchersProvider.future),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primaryDark, AppColors.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Promo Spesial',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: AppSpacing.sm),
                    Text(
                      'Pilih voucher saat memesan untuk memotong tarif kamu.',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.xl),

              const Text('Voucher Tersedia', style: AppTypography.sectionTitle),
              const SizedBox(height: AppSpacing.md),

              vouchers.when(
                // Voucher muat sebagai kartu skeleton, bukan spinner di tengah kosong.
                loading: () => const AppListSkeleton(items: 3, itemHeight: 64),
                error: (error, _) => ErrorState(
                  message: error is ApiException
                      ? error.message
                      : 'Gagal memuat promo',
                  onRetry: () => ref.invalidate(availableVouchersProvider),
                ),
                data: (items) => items.isEmpty
                    ? const EmptyState(
                        icon: AppIcons.promo,
                        title: 'Belum ada voucher',
                        message: 'Voucher baru akan muncul di sini',
                      )
                    : Column(
                        children: [
                          // Enam kartu pertama masuk berjenjang (maks 6 — §5.2).
                          for (var i = 0; i < items.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: AppSpacing.md),
                              child: i < 6
                                  ? EnterIn(
                                      delay: Duration(milliseconds: 30 * i),
                                      child: _VoucherCard(voucher: items[i]),
                                    )
                                  : _VoucherCard(voucher: items[i]),
                            ),
                        ],
                      ),
              ),

              const SizedBox(height: AppSpacing.xl),
              const Text('Cara pakai', style: AppTypography.sectionTitle),
              const SizedBox(height: AppSpacing.sm),
              const Text(
                'Buka layar pemesanan, pilih titik jemput dan tujuan, lalu tekan '
                '"Pilih voucher" sebelum menekan tombol pesan. Diskon akan dihitung '
                'ulang oleh server bersama tarif akhir.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Teks singkat di kotak kiri kartu voucher: `5K` untuk potongan rupiah,
/// `20%` untuk voucher persentase.
///
/// Di layar Promo tidak ada tarif, jadi `discount` selalu `null` — jangan pakai
/// `discount` mentah sebagai nominal (untuk voucher persentase `value` adalah angka
/// persen, bukan rupiah).
String _benefitBadge(ApiVoucher voucher) {
  if (voucher.type == 'percent') return '${voucher.value}%';
  return '${(voucher.discount ?? voucher.value) ~/ 1000}K';
}

class _VoucherCard extends StatelessWidget {
  const _VoucherCard({required this.voucher});

  final ApiVoucher voucher;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  voucher.type == 'percent' ? 'Diskon' : 'Rp',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  _benefitBadge(voucher),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: AppSpacing.md),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  voucher.code,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  voucher.description,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  voucher.minFare > 0
                      ? 'Min. transaksi ${formatRupiah(voucher.minFare)}'
                      : 'Tanpa minimum transaksi',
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
    );
  }
}
