import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Circular floating button typically overlaid on a map.
class MapFloatingButton extends StatelessWidget {
  const MapFloatingButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.backgroundColor = AppColors.surface,
    this.foregroundColor = AppColors.textPrimary,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      elevation: 2,
      shape: const CircleBorder(),
      shadowColor: Colors.black.withValues(alpha: 0.1),
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        iconSize: 22,
        color: foregroundColor,
        icon: Icon(icon),
      ),
    );
  }
}
