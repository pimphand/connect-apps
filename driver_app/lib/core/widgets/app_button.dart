import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum AppButtonVariant { primary, outlined, danger, dangerOutlined, ghost }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.icon,
    this.badgeCount = 0,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;
  final IconData? icon;

  /// Angka di sudut kanan atas tombol (mis. pesan chat belum dibaca). `0` = tanpa badge.
  final int badgeCount;

  bool get _disabled => onPressed == null || loading;

  Color get _loaderColor => switch (variant) {
    AppButtonVariant.primary || AppButtonVariant.danger => Colors.white,
    AppButtonVariant.outlined => AppColors.primary,
    AppButtonVariant.dangerOutlined => AppColors.error,
    AppButtonVariant.ghost => AppColors.textSecondary,
  };

  @override
  Widget build(BuildContext context) {
    final baseShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    final style = switch (variant) {
      AppButtonVariant.primary => FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.4),
        disabledForegroundColor: Colors.white,
        shape: baseShape,
        elevation: 0,
      ),
      AppButtonVariant.outlined => OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.primary, width: 1.5),
        shape: baseShape,
      ),
      // Garis tegas, bukan isian: tindakan merusak/menolak harus terbaca jelas tanpa
      // merebut peran dari tombol utama di sebelahnya.
      AppButtonVariant.dangerOutlined => OutlinedButton.styleFrom(
        foregroundColor: AppColors.error,
        side: const BorderSide(color: AppColors.error, width: 1.5),
        shape: baseShape,
      ),
      AppButtonVariant.danger => FilledButton.styleFrom(
        backgroundColor: AppColors.error,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.error.withValues(alpha: 0.4),
        disabledForegroundColor: Colors.white,
        shape: baseShape,
        elevation: 0,
      ),
      AppButtonVariant.ghost => TextButton.styleFrom(
        foregroundColor: AppColors.textSecondary,
        shape: baseShape,
      ),
    };

    Widget child;
    if (loading) {
      child = SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: _loaderColor,
        ),
      );
    } else {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20),
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    }

    final button = SizedBox(
      width: double.infinity,
      height: 50,
      child: switch (variant) {
        AppButtonVariant.primary || AppButtonVariant.danger => FilledButton(
          onPressed: _disabled ? null : onPressed,
          style: style,
          child: child,
        ),
        AppButtonVariant.outlined || AppButtonVariant.dangerOutlined => OutlinedButton(
          onPressed: _disabled ? null : onPressed,
          style: style,
          child: child,
        ),
        AppButtonVariant.ghost => TextButton(
          onPressed: _disabled ? null : onPressed,
          style: style,
          child: child,
        ),
      },
    );

    if (badgeCount <= 0) return button;

    // `Clip.none` supaya badge yang menempel sedikit ke luar sudut tombol tidak terpotong.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(top: -6, right: -6, child: _ButtonBadge(count: badgeCount)),
      ],
    );
  }
}

/// Penanda angka di sudut tombol; dibatasi `99+` supaya lebarnya tidak melebar tanpa batas.
class _ButtonBadge extends StatelessWidget {
  const _ButtonBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: AppColors.error,
        borderRadius: BorderRadius.circular(9),
        // Garis putih memisahkan badge dari tombol yang warnanya bisa mirip.
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          fontSize: 10,
          height: 1,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
