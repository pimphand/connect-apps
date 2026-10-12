import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Placeholder **skeleton** berkilau untuk konten yang sedang dimuat.
///
/// Menggantikan spinner-saja pada daftar/kartu: pengguna melihat bentuk halaman yang akan
/// muncul, bukan layar kosong berputar (§5.2 `docs/customer_app_redesign.md`).
/// Dibuat hanya dengan `ShaderMask` + `AnimationController` bawaan — tanpa dependensi baru.
///
/// `width`/`height` mengikuti bentuk konten aslinya (baris teks → lebar penuh + tinggi
/// kecil; kartu → tinggi kartu). Saat pengguna meminta reduce-motion, kilauan dimatikan
/// dan hanya kotak abu yang tampil.
class AppSkeleton extends StatefulWidget {
  const AppSkeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = AppRadius.sm,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<AppSkeleton> createState() => _AppSkeletonState();
}

class _AppSkeletonState extends State<AppSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    // Kilauan hanya dijalankan setelah reduce-motion diketahui (didChangeDependencies).
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: AppColors.border,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
    );


    if (MediaQuery.disableAnimationsOf(context)) return base;

    return AnimatedBuilder(
      animation: _shimmer,
      builder: (context, _) {
        // Pita cahaya bergerak kiri→kanan→kiri (sine) supaya loop mulus tanpa lompat.
        final t = _shimmer.value;
        final dx = (t < 0.5 ? t * 2 : 2 - t * 2) * 2 - 1; // −1 … 1 … −1
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(dx - 1.2, 0),
            end: Alignment(dx + 1.2, 0),
            colors: const [
              Color(0xFFE6E6E6),
              Color(0xFFF7F8F7),
              Color(0xFFE6E6E6),
            ],
          ).createShader(bounds),
          child: base,
        );
      },
    );
  }
}
