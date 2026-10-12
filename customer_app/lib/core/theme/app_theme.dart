import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color primary = Color(0xFF00AA13);
  static const Color primaryDark = Color(0xFF005A0E);
  static const Color primaryLight = Color(0xFFE6F7E9);

  static const Color background = Color(0xFFF7F8F7);
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF1C1B1F);
  static const Color textSecondary = Color(0xFF757575);
  static const Color border = Color(0xFFE6E6E6);

  static const Color success = Color(0xFF00AA13);
  static const Color warning = Color(0xFFFFB300);
  static const Color error = Color(0xFFE53935);

  /// Biru untuk penanda "posisi saat ini" di peta — konvensi peta yang sudah
  /// dikenal pengguna, jadi sengaja bukan warna brand.
  static const Color info = Color(0xFF1A73E8);
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

abstract final class AppTypography {
  static const TextStyle screenTitle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static TextStyle body = const TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  static const TextStyle supporting = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static const TextStyle price = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
}

abstract final class AppShadows {
  static List<BoxShadow> get card => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> get subtle => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];
}

/// Durasi baku animasi — satu tempat untuk seluruh angka waktu (bukan angka lepas).
///
/// Definisi & aturan pakai: `docs/customer_app_redesign.md` §3.
abstract final class AppDuration {
  /// Perubahan kecil dalam layar (tekan tombol, indikator).
  static const Duration instant = Duration(milliseconds: 100);

  /// Fade, chip status, ganti isi.
  static const Duration fast = Duration(milliseconds: 150);

  /// Transisi rute & elemen masuk.
  static const Duration base = Duration(milliseconds: 250);

  /// Sheet/dialog bila perlu lebih lambat sedikit.
  static const Duration slow = Duration(milliseconds: 350);
}

/// Kurva baku — sama untuk seluruh aplikasi supaya gerakan terasa satu bahasa.
abstract final class AppCurve {
  /// Masuk & perpindahan (kurva emphasized Material 3).
  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);

  /// Keluar — lebih cepat di awal supaya terasa responsif.
  static const Curve exit = Cubic(0.3, 0.0, 1.0, 1.0);

  /// Elemen muncul dari bawah (stagger masuk).
  static const Curve decelerate = Cubic(0.05, 0.7, 0.1, 1.0);
}

/// Skala ukuran ikon — tidak ada ukuran lepas di luar daftar ini.
abstract final class AppIconSize {
  static const double sm = 16; // di dalam baris teks/chip
  static const double md = 20; // daftar, kartu
  static const double lg = 24; // tombol, bottom nav
  static const double xl = 32; // aksi utama mengambang
}

/// Jembatan animasi ↔ preferensi aksesibilitas sistem.
abstract final class AppMotion {
  /// [duration] biasa, atau `Duration.zero` bila pengguna meminta reduce-motion.
  ///
  /// Semua animasi wajib melewati sini (bukan angka lepas) supaya "kurangi animasi"
  /// di setelan sistem benar-benar berlaku — lihat `docs/customer_app_redesign.md` §3.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}
