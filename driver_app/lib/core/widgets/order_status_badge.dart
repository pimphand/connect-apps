import 'package:flutter/material.dart';

import '../../core/models/models.dart';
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

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
