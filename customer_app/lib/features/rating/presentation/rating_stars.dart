import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';

import '../../../core/theme/app_theme.dart';

/// Bintang penilaian 1–5.
///
/// `onChanged == null` berarti mode **baca-saja** (dipakai setelah penumpang menilai).
/// Setiap bintang membawa label semantik "n dari 5 bintang" supaya pembaca layar ikut
/// terbaca, bukan hanya bentuk visualnya.
class RatingStars extends StatelessWidget {
  const RatingStars({
    super.key,
    required this.value,
    this.onChanged,
    this.size = 32,
  });

  /// Jumlah bintang terisi (0–5). `0` = belum memilih.
  final int value;
  final ValueChanged<int>? onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final interactive = onChanged != null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final star = index + 1;
        final filled = star <= value;

        final icon = Icon(
          filled ? AppIcons.starFilled : AppIcons.starEmpty,
          size: size,
          color: filled ? AppColors.warning : AppColors.border,
        );

        // "Pop" halus saat bintang terpilih (§5.2): skala 1,15 → 1 selama
        // `AppDuration.fast`. Keyed pada `filled` supaya animasi hanya jalan saat
        // pilihan berubah; reduce-motion membuat durasinya nol.
        final padded = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: TweenAnimationBuilder<double>(
            key: ValueKey(filled),
            tween: Tween(begin: filled ? 1.15 : 1.0, end: 1.0),
            duration: AppMotion.of(context, AppDuration.fast),
            curve: AppCurve.standard,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: icon,
          ),
        );

        if (!interactive) {
          return Semantics(label: '$star dari 5 bintang', child: padded);
        }

        return Semantics(
          button: true,
          label: '$star dari 5 bintang',
          child: InkResponse(
            onTap: () => onChanged!(star),
            radius: size,
            child: padded,
          ),
        );
      }),
    );
  }
}
