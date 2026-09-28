import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum AppButtonVariant { primary, outlined, danger, ghost }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;
  final IconData? icon;

  bool get _disabled => onPressed == null || loading;

  Color get _loaderColor => switch (variant) {
    AppButtonVariant.primary || AppButtonVariant.danger => Colors.white,
    AppButtonVariant.outlined => AppColors.primary,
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

    return SizedBox(
      width: double.infinity,
      height: 50,
      child: switch (variant) {
        AppButtonVariant.primary || AppButtonVariant.danger => FilledButton(
          onPressed: _disabled ? null : onPressed,
          style: style,
          child: child,
        ),
        AppButtonVariant.outlined => OutlinedButton(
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
  }
}
