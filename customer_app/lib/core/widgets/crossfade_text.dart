import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Teks — khususnya **angka** — yang berubah dengan crossfade halus: nilai lama
/// memudar turun, nilai baru naik dari bawah (§5.2 `docs/customer_app_redesign.md`).
///
/// Dipakai untuk tarif booking, saldo dompet, dan nominal mutasi supaya angka
/// tidak "loncat" saat data baru tiba. Durasi lewat `AppMotion.of` jadi otomatis
/// nol saat pengguna meminta reduce-motion.
class CrossfadeText extends StatelessWidget {
  const CrossfadeText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.overflow,
    this.maxLines,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextOverflow? overflow;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppDuration.fast),
      switchInCurve: AppCurve.standard,
      switchOutCurve: AppCurve.exit,
      transitionBuilder: (child, animation) {
        // Offset dalam pecahan tinggi teks — ±8 px untuk baris rupiah biasa.
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.35),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      // Kunci per nilai: ganti teks = ganti anak = transisi berjalan.
      child: Text(
        text,
        key: ValueKey<String>(text),
        style: style,
        textAlign: textAlign,
        overflow: overflow,
        maxLines: maxLines,
      ),
    );
  }
}
