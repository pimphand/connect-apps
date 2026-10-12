import 'package:flutter/material.dart';

import '../../core/models/models.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';

/// Small colored badge reflecting the order lifecycle.
class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      OrderStatus.pending => (AppColors.warning, 'Menunggu'),
      OrderStatus.searchingDriver => (AppColors.warning, 'Mencari Driver'),
      OrderStatus.driverAssigned ||
      OrderStatus.driverArriving ||
      OrderStatus.driverArrived ||
      OrderStatus.tripStarted => (AppColors.primary, 'Berlangsung'),
      OrderStatus.completed => (AppColors.primary, 'Selesai'),
      OrderStatus.cancelled => (AppColors.error, 'Dibatalkan'),
    };

    // Ikon status terminal (§4.3 redesain): sukses `check_circle`, galat
    // `error_outline`; status berjalan cukup warna + teks.
    final IconData? icon = switch (status) {
      OrderStatus.completed => AppIcons.success,
      OrderStatus.cancelled => AppIcons.error,
      _ => null,
    };

    // Perubahan status tidak "tempes" mengganti teks: warna meluruh dan label bersilang
    // ganti selama `AppDuration.fast` (§5.2 docs/customer_app_redesign.md).
    final duration = AppMotion.of(context, AppDuration.fast);

    return AnimatedContainer(
      duration: duration,
      curve: AppCurve.standard,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: AppCurve.standard,
        switchOutCurve: AppCurve.exit,
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: Row(
          key: ValueKey(label),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppIconSize.sm, color: color),
              const SizedBox(width: AppSpacing.xs),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
