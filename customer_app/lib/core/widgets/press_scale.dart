import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Umpan balik tekan bersama (§5.2 `docs/customer_app_redesign.md`): anak
/// mengecil ke [scale] (baku 0,98) selama jari menekan dan kembali utuh saat
/// lepas/batal — durasi `AppDuration.instant`, otomatis nol saat reduce-motion.
///
/// Satu implementasi untuk semua tombol dan kartu (`AppButton`, `AppCard`, tile
/// beranda) supaya seluruh aplikasi memberi rasa sentuh yang sama — "sekali,
/// otomatis menular". `Listener` membungkus anak supaya umpan balik skala tidak
/// berebut arena gestur dengan `InkWell` di dalamnya; [enabled] mematikan
/// rekaman tekan (mis. tombol nonaktif) tanpa mematikan tap-nya.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.scale = 0.98,
    this.enabled = true,
  });

  final Widget child;

  /// Skala tujuan saat ditekan; 1 = tanpa efek.
  final double scale;

  /// false → skala tetap 1 berapa pun tekanannya.
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !widget.enabled) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: AppMotion.of(context, AppDuration.instant),
        curve: AppCurve.standard,
        child: widget.child,
      ),
    );
  }
}
