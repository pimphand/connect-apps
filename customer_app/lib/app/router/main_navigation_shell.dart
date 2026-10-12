import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';

/// Shell that wraps the main bottom-navigation pages.
/// This keeps the bottom nav persistent across tabs.
///
/// Gaya mengikuti gambar referensi beranda (`docs/customer_app_redesign.md`
/// §6.1.E): **tab aktif = ikon putih di dalam lingkaran brand**, non-aktif =
/// ikon outline. Warna & label hidup di `bottomNavigationBarTheme` (tema punya
/// satu sumber — shell tidak menggaya sendiri lagi, kecuali tinggi bar yang
/// tidak punya padanan di tema).
class MainNavigationShell extends StatelessWidget {
  const MainNavigationShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Sisi kotak ikon tab. Aktif (lingkaran) dan non-aktif memakai kotak yang
  /// sama persis supaya tidak ada lompatan tata letak saat tab berganti.
  static const double _iconBox = 34;

  /// Tinggi bar — lingkaran 34 + label 12/11 muat di dalamnya.
  static const double _barHeight = 68;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      // Container (latar putih) membungkus SafeArea: warna dan bayangannya
      // menutup penuh dari tepi kiri–kanan sampai tepi fisik bawah layar
      // (area gesture bar tertutup — didukung mode edge-to-edge di main.dart),
      // sementara isi bar (ikon + label) duduk di atas inset aman. SafeArea
      // left/right dimatikan supaya di lanskap pun latar menyentuh kedua tepi.
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          left: false,
          right: false,
          child: SizedBox(
            height: _barHeight,
            child: BottomNavigationBar(
              currentIndex: navigationShell.currentIndex,
              onTap: (index) => _onTap(context, index),
              // Ukuran font pilihan tidak tersedia di tema — dua-satunya angka
              // yang tetap di sini (sama dengan `bottomNavigationBarTheme`).
              selectedFontSize: 12,
              unselectedFontSize: 11,
              items: [
                _item(context, AppIcons.home, AppIcons.homeActive, 'Beranda'),
                _item(
                  context,
                  AppIcons.activity,
                  AppIcons.activityActive,
                  'Aktivitas',
                ),
                _item(context, AppIcons.wallet, AppIcons.walletActive, 'Dompet'),
                // Promo bukan tab (12 Okt 2026): pintasan grid beranda
                // membukanya sebagai layar penuh di luar shell (lihat
                // app_router.dart), sehingga nav kini 4 item.
                _item(
                  context,
                  AppIcons.settings,
                  AppIcons.settingsActive,
                  'Pengaturan',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  BottomNavigationBarItem _item(
    BuildContext context,
    IconData icon,
    IconData selectedIcon,
    String label,
  ) {
    return BottomNavigationBarItem(
      icon: SizedBox.square(
        dimension: _iconBox,
        child: Center(child: Icon(icon, size: 20)),
      ),
      // Lingkaran tab aktif "muncul" (fade + membesar) saat tab menyala —
      // tanpa berpindah lintasan, sesuai §5.2 ("bottom nav pindah tab").
      // Reduce-motion → durasi nol, lingkaran langsung utuh.
      activeIcon: SizedBox.square(
        dimension: _iconBox,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: AppMotion.of(context, AppDuration.fast),
          curve: AppCurve.standard,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(selectedIcon, size: 20, color: Colors.white),
            ),
          ),
        ),
      ),
      label: label,
    );
  }

  void _onTap(BuildContext context, int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }
}
