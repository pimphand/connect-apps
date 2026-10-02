import 'package:flutter/material.dart';

import '../../../core/models/customer_wallet_models.dart';
import '../../../core/theme/app_theme.dart';

/// Status niat isi saldo sebagai label berwarna — dibaca sekali lihat, bukan dari kalimat.
///
/// Dipakai bersama oleh layar isi saldo dan riwayatnya supaya satu status tidak pernah
/// tampil dengan warna berbeda di dua tempat.
class TopUpStatusBadge extends StatelessWidget {
  const TopUpStatusBadge({super.key, required this.status});

  final CustomerTopUpStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status.wire) {
      'paid' => (AppColors.primaryLight, AppColors.primaryDark),
      'failed' => (AppColors.error.withValues(alpha: 0.08), AppColors.error),
      'expired' => (AppColors.background, AppColors.textSecondary),
      _ => (AppColors.background, AppColors.warning),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        status.label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: foreground),
      ),
    );
  }
}
