import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter/services.dart';

import '../../../core/models/customer_wallet_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import 'topup_status_badge.dart';

/// Membuka detail satu isi saldo dari riwayat.
///
/// Dipanggil sebagai reaksi atas sentuhan pengguna pada satu baris riwayat — bukan pembacaan
/// ulang ke server: seluruh isinya sudah ikut pada baris yang disentuh, jadi membukanya tidak
/// membutuhkan perjalanan jaringan kedua yang bisa gagal.
Future<void> showTopUpDetailSheet(BuildContext context, CustomerTopUpIntent intent) {
  return AppBottomSheet.show<void>(
    context: context,
    isScrollControlled: true,
    child: TopUpDetailSheet(intent: intent),
  );
}

/// Rincian satu niat isi saldo: nominal, status, penyedia, dan jejak waktunya.
///
/// Baris riwayat hanya memuat nominal, status, dan satu waktu — cukup untuk memindai, tetapi
/// tidak cukup untuk menjawab "kapan tagihan ini dibuat, kapan kedaluwarsa, dan mana nomor
/// referensinya saat menanyakan ke admin". Itulah yang dilengkapi lembar ini.
class TopUpDetailSheet extends StatelessWidget {
  const TopUpDetailSheet({super.key, required this.intent});

  final CustomerTopUpIntent intent;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Detail isi saldo', style: AppTypography.sectionTitle),
                ),
                TopUpStatusBadge(status: intent.status),
                const SizedBox(width: AppSpacing.sm),
                IconButton(
                  icon: const Icon(AppIcons.close),
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              formatRupiah(intent.amount),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(_note, style: AppTypography.supporting),
            const SizedBox(height: AppSpacing.lg),

            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _DetailRow(
                    icon: AppIcons.payment,
                    label: 'Nominal',
                    value: formatRupiah(intent.amount),
                  ),
                  _DetailRow(
                    icon: AppIcons.label,
                    label: 'Status',
                    value: intent.status.label,
                  ),
                  // Penyedia pembayaran sengaja tidak ditampilkan: penumpang tidak memilih
                  // gateway, jadi nama penyedia hanya menambah istilah yang tidak ia kenali.
                  _DetailRow(
                    icon: AppIcons.schedule,
                    label: 'Dibuat',
                    value: formatDateTime(intent.createdAt),
                    last: intent.expiresAt == null && intent.paidAt == null,
                  ),
                  if (intent.expiresAt != null)
                    _DetailRow(
                      icon: AppIcons.hourglass,
                      label: 'Berlaku sampai',
                      value: formatDateTime(intent.expiresAt),
                      last: intent.paidAt == null,
                    ),
                  if (intent.paidAt != null)
                    _DetailRow(
                      icon: AppIcons.successOutlined,
                      label: 'Dibayar',
                      value: formatDateTime(intent.paidAt),
                      last: true,
                    ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            AppCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(AppIcons.tag, size: 20, color: AppColors.textSecondary),
                      const SizedBox(width: AppSpacing.md),
                      const Expanded(
                        child: Text(
                          'Nomor referensi',
                          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(AppIcons.copy, size: 18),
                        tooltip: 'Salin nomor referensi',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _copyReference(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SelectableText(
                    intent.id.isEmpty ? '-' : intent.id,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Kalimat yang menjelaskan arti statusnya — yang tidak terbaca dari badge saja.
  String get _note => switch (intent.status.wire) {
    'paid' => 'Saldo sudah masuk ke ConnectPay-mu.',
    'expired' => 'Tagihan ini sudah kedaluwarsa dan tidak bisa dibayar lagi.',
    'failed' => 'Pembayaran tidak berhasil, jadi saldo tidak bertambah.',
    _ => intent.expiresAt != null
        ? 'Selesaikan pembayaran sebelum ${formatDateTime(intent.expiresAt)}.'
        : 'Masih menunggu pembayaran dari penyedia.',
  };

  Future<void> _copyReference(BuildContext context) async {
    if (intent.id.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: intent.id));
    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Nomor referensi disalin.')));
  }
}

/// Satu baris label–nilai di dalam kartu rincian.
class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: AppColors.textSecondary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!last) const Divider(height: 1, indent: 52, color: AppColors.border),
      ],
    );
  }
}
