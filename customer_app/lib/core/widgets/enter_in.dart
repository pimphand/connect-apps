import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Elemen masuk berjenjang (§5.2 `docs/customer_app_redesign.md`): fade + naik 8 px
/// selama `AppDuration.fast`, dimulai setelah [delay] — jeda antar elemen 30 ms,
/// maksimal 6 elemen per layar. Saat sistem meminta reduce-motion, animasi menjadi
/// nol lewat [AppMotion.of] sehingga konten tetap muncul tanpa tertahan.
///
/// Dipakai beranda (header/kartu/grid/promo) dan daftar Aktivitas; layar lain boleh
/// memakai pola yang sama selama mematuhi batas maks 6 elemen.
class EnterIn extends StatelessWidget {
  const EnterIn({super.key, required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final total = AppDuration.fast + delay;
    final duration = AppMotion.of(context, total);
    final startMs = delay.inMilliseconds;
    final totalMs = total.inMilliseconds;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: startMs == 0
          ? AppCurve.decelerate
          : Interval(startMs / totalMs, 1.0, curve: AppCurve.decelerate),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}
