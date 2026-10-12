import 'dart:math' as math;
import '../../../core/theme/app_icons.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../order/data/order_tracking_data.dart';

/// Alasan pembatalan dikirim apa adanya ke `POST /orders/{id}/cancel`
/// (server menuntut alasan minimal 5 karakter).
///
/// Sheet ini `watch` controller pelacakan order, bukan hanya `read` — supaya
/// provider-nya tetap hidup selama permintaan berjalan walaupun sheet dibuka dari
/// layar yang tidak memantau order (mis. layar detail riwayat).
class CancellationSheet extends ConsumerStatefulWidget {
  const CancellationSheet({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<CancellationSheet> createState() => _CancellationSheetState();
}

class _CancellationSheetState extends ConsumerState<CancellationSheet> {
  static const _reasons = [
    'Driver terlalu lama',
    'Salah titik jemput',
    'Berubah pikiran',
    'Driver minta dibatalkan',
    'Alasan lain',
  ];

  String? _selectedReason;
  final _otherReasonController = TextEditingController();

  @override
  void dispose() {
    _otherReasonController.dispose();
    super.dispose();
  }

  String? get _reason {
    if (_selectedReason == null) return null;
    if (_selectedReason == 'Alasan lain') {
      final custom = _otherReasonController.text.trim();
      if (custom.length < 5) return null;
      return custom;
    }
    return _selectedReason;
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null) return;

    // Router diambil sebelum pop supaya tetap valid setelah sheet ditutup.
    final router = GoRouter.of(context);

    final ok = await ref
        .read(orderTrackingProvider(widget.orderId).notifier)
        .cancelOrder(reason);

    if (!mounted) return;

    if (ok) {
      Navigator.of(context).pop();
      router.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracking = ref.watch(orderTrackingProvider(widget.orderId));
    final submitting = tracking.cancelling;

    // Tinggi papan ketik. `showModalBottomSheet` mengunci sheet di dasar layar
    // dan **tidak** mengangkat isinya saat papan ketik muncul — karena itu
    // padding ini yang diperlukan supaya pilihan alasan dan tombol konfirmasi
    // tidak tertutup papan ketik saat pengguna menulis alasan.
    final media = MediaQuery.of(context);
    final keyboardInset = media.viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Container(
        // Saat papan ketik terbuka, tinggi sheet ikut menyusut dan isinya
        // digulir (bukan dipotong), jadi tombol tetap bisa dijangkau.
        constraints: BoxConstraints(
          maxHeight: math.max(
            0,
            media.size.height - media.padding.top - keyboardInset - AppSpacing.xxl,
          ),
        ),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                'Kenapa dibatalkan?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.lg),

            // Hanya daftar alasan yang digulir.
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ..._reasons.map(
                      (reason) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _ReasonOption(
                          reason: reason,
                          isSelected: _selectedReason == reason,
                          onTap: () => setState(() => _selectedReason = reason),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Kolom alasan dan tombol konfirmasi sengaja berada di luar area
            // gulir — keduanya harus selalu terlihat saat papan ketik terbuka
            // (pengguna harus bisa membaca tulisan dan menekan konfirmasi tanpa
            // menggulir dulu).
            if (_selectedReason == 'Alasan lain')
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  0,
                ),
                child: TextField(
                  controller: _otherReasonController,
                  autofocus: true,
                  maxLines: 3,
                  minLines: 2,
                  maxLength: 280,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Tulis alasan pembatalan (min. 5 karakter)',
                  ),
                ),
              ),

            // Pesan kesalahan muncul/hilang dengan fade — bukan tempes (§5.2).
            AnimatedSwitcher(
              duration: AppMotion.of(context, AppDuration.fast),
              switchInCurve: AppCurve.standard,
              switchOutCurve: AppCurve.exit,
              child: tracking.errorMessage == null
                  ? null
                  : Padding(
                      key: ValueKey(tracking.errorMessage),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        0,
                      ),
                      child: Text(
                        tracking.errorMessage!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.error,
                        ),
                      ),
                    ),
            ),

            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                media.padding.bottom + AppSpacing.lg,
              ),
              child: AppButton(
                label: 'Konfirmasi pembatalan',
                variant: AppButtonVariant.danger,
                loading: submitting,
                onPressed: _reason == null || submitting ? null : _submit,
              ),
            ),
          ],
        ),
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
      child: AnimatedContainer(
        // Alasan terpilih ditandai garis + latar yang meluruh — bukan tertukar
        // mendadak (§6 cancellation, §5.2).
        duration: AppMotion.of(context, AppDuration.fast),
        curve: AppCurve.standard,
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
                  color: isSelected ? AppColors.error : AppColors.textPrimary,
                ),
              ),
            ),
            if (isSelected)
              const Icon(AppIcons.success, color: AppColors.error, size: 20),
          ],
        ),
      ),
    );
  }
}
