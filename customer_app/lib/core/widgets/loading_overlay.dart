import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Full area loading overlay with optional label.
class LoadingOverlay extends StatelessWidget {
  const LoadingOverlay({super.key, this.message, this.blocking = true});

  final String? message;
  final bool blocking;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(color: AppColors.primary),
        if (message != null) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            message!,
            style: AppTypography.body,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );

    if (!blocking) {
      return Center(child: content);
    }

    return Stack(
      children: [
        ModalBarrier(dismissible: false, color: Colors.black26),
        Center(child: content),
      ],
    );
  }
}
