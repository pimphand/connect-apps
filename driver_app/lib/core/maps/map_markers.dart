import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Ikon motor yang bergerak di peta — gaya ojol (lingkaran putih + glyph motor
/// yang berputar mengikuti arah jalan), bukan pin peta biasa.
///
/// `bearingDegrees` datang dari server (`progress.bearing_degrees`, 0° = utara),
/// jadi app tidak perlu menghitung arah sendiri.
class MotorcycleMarker extends StatefulWidget {
  const MotorcycleMarker({
    super.key,
    this.bearingDegrees = 0,
    this.size = 46,
    this.showPulse = false,
    this.badgeColor = AppColors.primaryDark,
    this.iconColor = Colors.white,
  });

  final double bearingDegrees;
  final double size;

  /// Denyut halus lingkaran di belakang ikon (tanda posisi hidup).
  final bool showPulse;
  final Color badgeColor;
  final Color iconColor;

  @override
  State<MotorcycleMarker> createState() => _MotorcycleMarkerState();
}

class _MotorcycleMarkerState extends State<MotorcycleMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.showPulse) _pulse.repeat();
  }

  @override
  void didUpdateWidget(MotorcycleMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showPulse && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!widget.showPulse && _pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.badgeColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Transform.rotate(
        // Ikon diputar, bukan lingkarannya: badge tetap bulat, hanya arah motor
        // yang berubah — persis penanda driver di aplikasi ojol.
        angle: widget.bearingDegrees * math.pi / 180,
        child: Icon(
          Icons.two_wheeler,
          color: widget.iconColor,
          size: widget.size * 0.52,
        ),
      ),
    );

    if (!widget.showPulse) return badge;

    return SizedBox(
      width: widget.size * 1.7,
      height: widget.size * 1.7,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final progress = _pulse.value;
              return Container(
                width: widget.size * (1 + progress * 0.7),
                height: widget.size * (1 + progress * 0.7),
                decoration: BoxDecoration(
                  color: widget.badgeColor.withValues(
                    alpha: 0.18 * (1 - progress),
                  ),
                  shape: BoxShape.circle,
                ),
              );
            },
          ),
          badge,
        ],
      ),
    );
  }
}

/// Penanda "Anda di sini": titik biru dengan cincin putih dan halo lembut,
/// gaya titik posisi pengguna yang sudah dikenal di aplikasi peta.
///
/// Dipakai hanya selama titik jemput belum ditetapkan; sesudahnya pin jemput
/// yang menandai posisi tersebut supaya tidak ada dua penanda bertumpuk.
class CurrentLocationMarker extends StatelessWidget {
  const CurrentLocationMarker({
    super.key,
    this.size = 16,
    this.color = AppColors.info,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: size * 2.2,
        height: size * 2.2,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Penanda titik jemput: titik kecil biru/hijau dengan cincin putih.
class PickupMarker extends StatelessWidget {
  const PickupMarker({
    super.key,
    this.size = 18,
    this.color = AppColors.primary,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return _DotMarker(size: size, color: color);
  }
}

/// Penanda tujuan: pin merah (atau warna kustom).
class DestinationMarker extends StatelessWidget {
  const DestinationMarker({
    super.key,
    this.size = 18,
    this.color = AppColors.error,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return _DotMarker(size: size, color: color);
  }
}

class _DotMarker extends StatelessWidget {
  const _DotMarker({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }
}
