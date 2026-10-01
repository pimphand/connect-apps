import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/settings_data.dart';

/// Pengaturan driver (§10.7): preferensi tampilan, versi aplikasi, dan kebijakan privasi.
///
/// Sengaja **tidak** memuat profil atau tombol Keluar — keduanya ada di tab Profil. Dulu layar
/// ini menampilkan saldo dan metode pembayaran karena itu milik aplikasi penumpang; di sini
/// isinya hanya preferensi yang memang berlaku untuk driver.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Preferensi', style: AppTypography.sectionTitle),
                const SizedBox(height: AppSpacing.md),
                const Text(
                  'Satuan jarak',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Mengubah tampilan jarak di beranda, order aktif, dan riwayat.',
                  style: AppTypography.supporting,
                ),
                const SizedBox(height: AppSpacing.md),
                SegmentedButton<DistanceUnit>(
                  segments: const [
                    ButtonSegment(
                      value: DistanceUnit.kilometers,
                      label: Text('km'),
                      icon: Icon(Icons.straighten, size: 16),
                    ),
                    ButtonSegment(
                      value: DistanceUnit.miles,
                      label: Text('mi'),
                      icon: Icon(Icons.social_distance, size: 16),
                    ),
                  ],
                  selected: {settings.distanceUnit},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) => ref
                      .read(settingsProvider.notifier)
                      .setDistanceUnit(selection.first),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Notifikasi', style: AppTypography.sectionTitle),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Notifikasi order di luar aplikasi belum tersedia. Tawaran order '
                        'di beranda tetap berbunyi sendiri selama aplikasinya terbuka dan '
                        'kamu Online.',
                        style: AppTypography.supporting,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: const Text(
                        'Belum aktif',
                        style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tentang', style: AppTypography.sectionTitle),
                const SizedBox(height: AppSpacing.md),
                _InfoRow(label: 'Aplikasi', value: AppConfig.appName),
                _InfoRow(label: 'Versi', value: AppConfig.appVersion),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  label: 'Kebijakan privasi',
                  variant: AppButtonVariant.outlined,
                  icon: Icons.privacy_tip_outlined,
                  onPressed: () => _showPrivacy(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Versi ringkas kebijakan yang berlaku di aplikasi ini.
  ///
  /// Ditulis di aplikasi (bukan membuka tautan web) karena isinya pendek dan sudah pasti
  /// yang dijanjikan fitur v1: data yang dikirim hanyalah posisi saat bertugas.
  void _showPrivacy(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Kebijakan privasi', style: AppTypography.sectionTitle),
              const SizedBox(height: AppSpacing.md),
              const Text(
                '• Posisi lokasi dikirim ke server hanya saat kamu Online atau sedang '
                'menjalankan order, dan berhenti begitu keduanya tidak berlaku.\n'
                '• Nomor telepon dan nama penumpang baru terlihat setelah order ditugaskan '
                'kepadamu.\n'
                '• Token sesi disimpan di penyimpanan aman perangkat, bukan di penyimpanan '
                'biasa.\n'
                '• Aplikasi ini tidak menyimpan kata sandi dan tidak memasang pelacak iklan.',
                style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: 'Mengerti',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
