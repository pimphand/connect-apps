import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';

class CancellationSheet extends StatefulWidget {
  const CancellationSheet({super.key, required this.orderId});

  final String orderId;

  @override
  State<CancellationSheet> createState() => _CancellationSheetState();
}

class _CancellationSheetState extends State<CancellationSheet> {
  String? _selectedReason;
  final _otherReasonController = TextEditingController();
  bool _isSubmitting = false;

  final _reasons = const [
    'Driver terlalu lama',
    'Salah titik jemput',
    'Berubah pikiran',
    'Driver minta dibatalkan',
    'Alasan lain',
  ];

  @override
  void dispose() {
    _otherReasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        MediaQuery.of(context).padding.bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Title
          const Text(
            'Kenapa dibatalkan?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Reason options
          ..._reasons.map((reason) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _ReasonOption(
                reason: reason,
                isSelected: _selectedReason == reason,
                onTap: () {
                  setState(() {
                    _selectedReason = reason;
                  });
                },
              ),
            );
          }),

          // Other reason text field
          if (_selectedReason == 'Alasan lain') ...[
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _otherReasonController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Tulis alasan pembatalan...',
                hintStyle: TextStyle(
                  color: AppColors.textSecondary.withValues(alpha: 0.6),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: const BorderSide(color: AppColors.primary),
                ),
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.xl),

          // Confirm button
          AppButton(
            label: 'Konfirmasi pembatalan',
            variant: AppButtonVariant.danger,
            loading: _isSubmitting,
            onPressed: _selectedReason != null
                ? () async {
                    setState(() {
                      _isSubmitting = true;
                    });

                    // TODO: Call API to cancel order

                    // Simulate API call
                    await Future.delayed(const Duration(seconds: 1));

                    if (context.mounted) {
                      context.pop(); // Close bottom sheet
                      context.pop(); // Go back to home
                    }
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

class _ReasonOption extends StatelessWidget {
  const _ReasonOption({
    required this.reason,
    required this.isSelected,
    required this.onTap,
  });

  final String reason;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.error.withValues(alpha: 0.08)
              : AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: isSelected ? AppColors.error : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                reason,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color:
                      isSelected ? AppColors.error : AppColors.textPrimary,
                ),
              ),
            ),
            if (isSelected)
              const Icon(
                Icons.check_circle,
                color: AppColors.error,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}
