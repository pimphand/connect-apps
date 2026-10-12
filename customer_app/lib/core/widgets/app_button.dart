import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'press_scale.dart';

enum AppButtonVariant { primary, outlined, danger, ghost }

/// Tombol utama aplikasi.
///
/// Selain tampilannya, ia memberi **umpan balik tekan** yang halus: tombol mengecil ke
/// 0,98 saat ditekan dan kembali (`AppDuration.instant`) — §5.2
/// `docs/customer_app_redesign.md`. `Listener` membungkus tombol supaya tidak berebut
/// arena gestur dengan tombolnya sendiri.
class AppButton extends StatefulWidget {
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

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool get _disabled => widget.onPressed == null || widget.loading;

  Color get _loaderColor => switch (widget.variant) {
    AppButtonVariant.primary || AppButtonVariant.danger => Colors.white,
    AppButtonVariant.outlined => AppColors.primary,
    AppButtonVariant.ghost => AppColors.textSecondary,
  };

  @override
  Widget build(BuildContext context) {
    final baseShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    final style = switch (widget.variant) {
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
    if (widget.loading) {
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
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 20),
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Text(
              widget.label,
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
      child: switch (widget.variant) {
        AppButtonVariant.primary || AppButtonVariant.danger => FilledButton(
          onPressed: _disabled ? null : widget.onPressed,
          style: style,
          child: child,
        ),
        AppButtonVariant.outlined => OutlinedButton(
          onPressed: _disabled ? null : widget.onPressed,
          style: style,
          child: child,
        ),
        AppButtonVariant.ghost => TextButton(
          onPressed: _disabled ? null : widget.onPressed,
          style: style,
          child: child,
        ),
      },
    );

    // Umpan balik tekan: mengecil halus saat jari turun, kembali saat lepas/batal
    // (wujud bersama `PressScale` — §5.2, dipakai AppCard & tile beranda juga).
    final pressed = PressScale(enabled: !_disabled, child: button);

    if (widget.badgeCount <= 0) return pressed;

    // `Clip.none` supaya badge yang menempel sedikit ke luar sudut tombol tidak terpotong.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        pressed,
        Positioned(top: -6, right: -6, child: _ButtonBadge(count: widget.badgeCount)),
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
