import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/crossfade_text.dart';
import '../../home/data/home_data.dart';

/// Tab **Dompet** — padanan "Payment" pada gambar referensi beranda
/// (`docs/customer_app_redesign.md` §6.1.E).
///
/// Layar ringkas yang menyatukan dua layar wallet yang sudah ada: `/topup`
/// (isi saldo) dan `/topup/history` (riwayat). Tidak ada logika bisnis baru —
/// saldo dibaca dari provider beranda yang sama (`GET /api/v1/me`), jadi
/// angkanya identik dengan kartu saldo di beranda.
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(homeProfileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Dompet')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(homeProfileProvider),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              // Ringkasan saldo.
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  boxShadow: AppShadows.card,
                ),
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Saldo', style: AppTypography.sectionTitle),
                    const SizedBox(height: AppSpacing.sm),
                    if (profile.isLoading)
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else if (profile.hasError)
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Gagal memuat saldo',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.error,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => ref.invalidate(homeProfileProvider),
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      )
                    else
                      // Nominal berubah dengan crossfade saat saldo disegarkan (§5.2).
                      CrossfadeText(
                        formatRupiah(profile.valueOrNull?.balance ?? 0),
                        style: AppTypography.screenTitle,
                      ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.xl),

              // Ikon uang/riwayat satu varian dengan pintasan di beranda (§6):
              // `wallet` untuk isi saldo, `receipt_long_outlined` untuk riwayat.
              _WalletAction(
                icon: AppIcons.wallet,
                title: 'Isi saldo',
                subtitle: 'Tambah saldo ConnectPay',
                onTap: () => context.push(AppRoutes.topUp),
              ),
              const SizedBox(height: AppSpacing.md),
              _WalletAction(
                icon: AppIcons.activity,
                title: 'Riwayat isi saldo',
                subtitle: 'Mutasi masuk & keluar',
                onTap: () => context.push(AppRoutes.topUpHistory),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris pintasan wallet: ikon berlatar tint + judul + keterangan + chevron.
class _WalletAction extends StatelessWidget {
  const _WalletAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: AppShadows.subtle,
        ),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                icon,
                color: AppColors.primaryDark,
                size: AppIconSize.lg,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              AppIcons.chevron,
              color: AppColors.textSecondary,
              size: AppIconSize.md,
            ),
          ],
        ),
      ),
    );
  }
}
