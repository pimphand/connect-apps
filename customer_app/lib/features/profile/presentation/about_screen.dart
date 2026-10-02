import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app/config/app_config.dart';
import '../../../core/theme/app_theme.dart';

/// Versi aplikasi dari paket native, mis. `1.0.0 (1)`.
///
/// `null` bila pluginnya tidak tersedia (mis. uji unit tanpa platform channel) — layarnya
/// menampilkan tanda hubung, bukan ikut gagal hanya karena nomor versi belum terbaca.
final appVersionProvider = FutureProvider.autoDispose<String?>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return info.buildNumber.isEmpty ? info.version : '${info.version} (${info.buildNumber})';
  } catch (_) {
    return null;
  }
});

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Tentang aplikasi')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Image.asset('assets/images/logo.png', height: 72),
            ),
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Text(AppConfig.appName, style: AppTypography.screenTitle),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Center(
              child: Text(
                'Pesan motor, diantar ke tujuan.',
                style: AppTypography.supporting,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _AboutRow(label: 'Versi aplikasi', value: version.valueOrNull ?? '-'),
                  _AboutRow(
                    label: 'Protokol kanal',
                    value: 'v${AppConfig.supportedChannelProtocolVersion}',
                    last: true,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),
            const Text(
              'Connect menghubungkan penumpang dengan driver motor di sekitarnya. Tarif '
              'dihitung server dari jarak rute, dan saldo ConnectPay bisa dipakai untuk '
              'membayar perjalanan.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            const Center(
              child: Text('© 2026 Connect', style: AppTypography.supporting),
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        if (!last) const Divider(height: 1, indent: AppSpacing.lg, color: AppColors.border),
      ],
    );
  }
}
