import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Ikon driver yang tampil di peta.
///
/// Berkas di `assets/images/` adalah salinan `assets/icon-driver.png` di akar repo (192 px,
/// RGBA, latar transparan) yang didaftarkan sebagai aset Flutter. Ukurannya sudah pas untuk
/// ditampilkan ±46 px di peta, jadi tidak ada gambar besar yang ikut terkirim ke tiap perangkat.
const String driverMarkerAsset = 'assets/images/driver_marker.png';

/// Ikon driver yang bergerak di peta: ikonnya sendiri, diputar mengikuti arah jalan — bukan pin
/// peta biasa, dan **tanpa** lingkaran/latar di belakangnya.
///
/// `bearingDegrees` datang dari server (`progress.bearing_degrees`, 0° = utara),
/// jadi app tidak perlu menghitung arah sendiri.
class MotorcycleMarker extends StatefulWidget {
  const MotorcycleMarker({
    super.key,
    this.bearingDegrees = 0,
    this.size = 46,
    this.showPulse = false,
    this.pulseColor = AppColors.primaryDark,
  });

  final double bearingDegrees;
  final double size;

  /// Denyut halus di belakang ikon (tanda posisi hidup).
  final bool showPulse;

  /// Warna denyutnya — satu-satunya lingkaran yang tersisa, dan hanya muncul saat [showPulse].
  final Color pulseColor;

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
    // Tanpa lingkaran, cincin, maupun latar: yang tampil di peta hanya ikonnya sendiri.
    // Ikonnya yang diputar mengikuti `bearing_degrees` dari server — itulah penanda arahnya.
    final marker = Transform.rotate(
      angle: widget.bearingDegrees * math.pi / 180,
      child: Image.asset(
        driverMarkerAsset,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
      ),
    );

    if (!widget.showPulse) return marker;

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
                  color: widget.pulseColor.withValues(
                    alpha: 0.18 * (1 - progress),
                  ),
                  shape: BoxShape.circle,
                ),
              );
            },
          ),
          marker,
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
}/// Penanda titik yang sedang dipilih — dipaku di **tengah layar**, bukan di
/// koordinat tertentu: pengguna menggeser peta, lalu ikon ini tetap diam di
/// pusat layar sehingga pusat kameralah yang menjadi titik (gaya Gojek/Grab).
///
/// Hanya ikonnya sendiri tanpa lingkaran/latar (permintaan eksplisit):
/// ujung bawah glyph (ujung pin / kaki orang) diangkat tepat ke titik tengah
/// layar, supaya yang terlihat di peta menunjuk koordinat yang nanti diambil.
/// Dipakai `RideMap` lewat properti `centerPinIcon`/`centerPinColor`.
class CenterPinMarker extends StatelessWidget {
  const CenterPinMarker({
    super.key,
    required this.icon,
    this.color = AppColors.info,
    this.size = 48,
  });

  final IconData icon;
  final Color color;

  /// Tinggi kotak ikon; glyph-nya digeser ke atas setengah tinggi sehingga
  /// tepi bawahnya berada di titik tengah layar.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: Offset(0, -size / 2),
      child: Icon(icon, size: size, color: color),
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
