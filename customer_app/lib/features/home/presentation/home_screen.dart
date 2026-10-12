import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/location/location_service.dart';
import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../profile/data/saved_address.dart';
import '../../profile/data/saved_addresses_data.dart';
import '../../profile/presentation/saved_address_ui.dart';
import '../../promo/presentation/promo_screen.dart';
import '../data/home_data.dart';

/// Beranda mengikuti gambar referensi baru
/// (`docs/redesain/customer_app/app_customer_home.png`, spesifikasi §6.1
/// `docs/customer_app_redesign.md`): header gradien + sapaan → kartu saldo yang
/// menimpa header → grid layanan lingkaran → promo horizontal → lokasi tersimpan.
///
/// Struktur & gaya persis gambar; isinya fitur Connect yang sudah ada.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(homeProfileProvider);
    final services = ref.watch(homeServicesProvider);
    final savedAddresses = ref.watch(savedAddressesProvider);
    final vouchers = ref.watch(availableVouchersProvider);

    // GPS tetap dibaca sekali di beranda (prewarm) walaupun baris lokasi sudah
    // dihapus dari header (§6.1.A): layar booking langsung punya titik jemput
    // dari pembacaan yang sama — dikunci `home_current_location_test`.
    ref.watch(currentLocationProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            // Lokasi ikut disegarkan saat pengguna menarik layar.
            ref.invalidate(currentLocationProvider);
            final profile = ref.refresh(homeProfileProvider.future);
            await profile;
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // A. Sapaan menurut jam + nama penumpang, polos di atas latar
              // halaman (gradien/lingkaran glow dihapus 12 Okt 2026). Ikut masuk
              // berjenjang seperti elemen lain — maks 6, jeda 30 ms (§5.2).
              SliverToBoxAdapter(
                child: EnterIn(
                  delay: Duration.zero,
                  child: _HomeHeader(
                    greeting: greetingFor(DateTime.now()),
                    name: profile.valueOrNull?.name,
                  ),
                ),
              ),

              // B. Kartu saldo + empat aksi cepat: Isi Saldo, Riwayat, Dompet,
              // Profil (diperbarui 12 Okt 2026).
              SliverToBoxAdapter(
                child: EnterIn(
                  delay: const Duration(milliseconds: 30),
                  child: _BalanceCard(
                    balance: profile.valueOrNull?.balance,
                    loading: profile.isLoading,
                    errorMessage:
                        profile.hasError ? 'Gagal memuat saldo' : null,
                    onRetry: () => ref.invalidate(homeProfileProvider),
                    onBalanceTap: () => context.go(AppRoutes.wallet),
                    onTopUp: () => context.push(AppRoutes.topUp),
                    onHistory: () => context.go(AppRoutes.activity),
                    onWallet: () => context.go(AppRoutes.wallet),
                    onProfile: () => context.push(AppRoutes.profile),
                  ),
                ),
              ),

              // C. Grid layanan 4 kolom, lingkaran tint (§6.1.C): Motor, Mobil,
              // Food (segera), Alamat, Promo, Pengaturan, Profil.
              SliverToBoxAdapter(
                child: EnterIn(
                  delay: const Duration(milliseconds: 60),
                  child: _ServiceGrid(
                    services: services,
                    onServiceSelected: (service) {
                      if (!service.available) return;
                      context.push(
                        AppRoutes.booking,
                        extra: BookingArguments(serviceId: service.id),
                      );
                    },
                    onShortcut: (shortcut) =>
                        _openShortcut(context, shortcut),
                  ),
                ),
              ),

              // D. Seksi "Promo Untukmu" horizontal (§6.1.D).
              SliverToBoxAdapter(
                child: EnterIn(
                  delay: const Duration(milliseconds: 90),
                  child: _PromoSection(
                    vouchers: vouchers,
                    onSeeAll: () => context.push(AppRoutes.promo),
                    onRetry: () =>
                        ref.invalidate(availableVouchersProvider),
                  ),
                ),
              ),

              // Lokasi tersimpan — dipertahankan di bawah seksi promo (§6.1.D).
              SliverToBoxAdapter(
                child: EnterIn(
                  delay: const Duration(milliseconds: 120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.xl,
                          AppSpacing.lg,
                          AppSpacing.md,
                        ),
                        child: Text(
                          'Lokasi Tersimpan',
                          style: AppTypography.sectionTitle,
                        ),
                      ),
                      _SavedLocations(
                        addresses: savedAddresses,
                        // Pintasan lokasi memakai layanan yang benar-benar ada
                        // di beranda — kalau tidak, halaman ini memesan layanan
                        // yang tidak ia tawarkan.
                        onTap: (address) => context.push(
                          AppRoutes.booking,
                          extra: BookingArguments(
                            serviceId: 'motor',
                            destination: address.toApiLocation(),
                          ),
                        ),
                        onManage: () => context.push(AppRoutes.savedAddresses),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom padding
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        ),
      ),
    );
  }

  /// Pintasan grid → tujuannya sesuai §6.1.C (tab vs layar penuh).
  void _openShortcut(BuildContext context, _HomeShortcut shortcut) {
    switch (shortcut) {
      case _HomeShortcut.food:
        // Belum dirilis — hanya memberi kabar, tanpa navigasi.
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Fitur Food segera hadir.')),
        );
      case _HomeShortcut.addresses:
        context.push(AppRoutes.savedAddresses);
      case _HomeShortcut.promo:
        // Promo kini layar penuh di luar shell (bukan tab) — 12 Okt 2026.
        context.push(AppRoutes.promo);
      case _HomeShortcut.settings:
        context.go(AppRoutes.settings);
      case _HomeShortcut.profile:
        context.push(AppRoutes.profile);
    }
  }
}

/// A. Sapaan tengah tanpa dekorasi latar (§6.1.A).
///
/// Baris lokasi sudah dihapus (gambar tidak punya); akses alamat pindah ke
/// pintasan **Alamat** di grid. Gradien hijau dan lingkaran glow putih dihapus
/// pada 12 Okt 2026: tanpa DecoratedBox gradien, baris "Saldo" kartu saldo di
/// bawah bisa langsung disentuh tanpa IgnorePointer pembungkus.
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.greeting, this.name});

  final String greeting;
  final String? name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Text.rich(
        TextSpan(
          text: name == null ? '$greeting!' : '$greeting, ',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w400,
            color: AppColors.primaryDark,
          ),
          children: [
            if (name != null)
              TextSpan(
                text: '$name!',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// B. Kartu saldo: baris "Saldo" (tap → tab Dompet) + empat aksi cepat —
/// Isi Saldo, Riwayat, Dompet, Profil (§6.1.B, diperbarui 12 Okt 2026).
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.loading,
    required this.onRetry,
    required this.onBalanceTap,
    required this.onTopUp,
    required this.onHistory,
    required this.onWallet,
    required this.onProfile,
    this.errorMessage,
  });

  final int? balance;
  final bool loading;
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback onBalanceTap;
  final VoidCallback onTopUp;
  final VoidCallback onHistory;
  final VoidCallback onWallet;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: AppShadows.card,
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Baris saldo — seluruhnya bisa ditap → tab Dompet.
            InkWell(
              key: const ValueKey('home-balance'),
              onTap: onBalanceTap,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    const Text('Saldo', style: AppTypography.sectionTitle),
                    const Spacer(),
                    if (loading)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      // Angka saldo crossfade saat profil disegarkan (§6.1.B).
                      CrossfadeText(
                        balance == null ? '—' : formatRupiah(balance!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    const SizedBox(width: AppSpacing.xs),
                    const Icon(
                      AppIcons.chevron,
                      size: AppIconSize.md,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
            // Panel galat muncul/hilang lewat crossfade, bukan if mendadak
            // (§5.2 "muncul/hilang panel").
            AnimatedSwitcher(
              duration: AppMotion.of(context, AppDuration.fast),
              switchInCurve: AppCurve.standard,
              switchOutCurve: AppCurve.exit,
              child: errorMessage == null
                  ? const SizedBox.shrink()
                  : GestureDetector(
                      key: ValueKey(errorMessage),
                      onTap: onRetry,
                      child: Text(
                        errorMessage!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.error,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                // `PressScale` membungkus tiap aksi: mengecil halus 0,98
                // saat ditekan (§5.2) tanpa berebut gestur dengan InkWell-nya.
                Expanded(
                  child: PressScale(
                    child: _QuickAction(
                      key: const ValueKey('home-quick-topup'),
                      icon: AppIcons.wallet,
                      label: 'Isi Saldo',
                      onTap: onTopUp,
                    ),
                  ),
                ),
                Expanded(
                  child: PressScale(
                    child: _QuickAction(
                      key: const ValueKey('home-quick-history'),
                      icon: AppIcons.activity,
                      label: 'Riwayat',
                      onTap: onHistory,
                    ),
                  ),
                ),
                Expanded(
                  child: PressScale(
                    child: _QuickAction(
                      key: const ValueKey('home-quick-wallet'),
                      icon: AppIcons.payment,
                      label: 'Dompet',
                      onTap: onWallet,
                    ),
                  ),
                ),
                Expanded(
                  child: PressScale(
                    child: _QuickAction(
                      key: const ValueKey('home-quick-profile'),
                      icon: AppIcons.profile,
                      label: 'Profil',
                      onTap: onProfile,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Aksi cepat di dalam kartu saldo: kotak tint + titik aksen hijau + label —
/// mengikuti gaya Pay/Request/Top-Up/Rewards pada gambar (§6.1.B).
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Center(
                    child: Icon(
                      icon,
                      size: AppIconSize.lg,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
                // Titik aksen "badge" di pojok — ada pada gambar referensi.
                Positioned(
                  top: 3,
                  right: 3,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pintasan non-layanan pada grid (§6.1.C).
///
/// `food` belum dirilis: lencana "Segera" tampil di kanan atas ikonnya dan
/// menunya hanya menampilkan pesan — tanpa navigasi.
enum _HomeShortcut { food, addresses, promo, settings, profile }

/// C. Grid layanan 4 kolom — lingkaran tint hijau + label, mengikuti gambar
/// referensi (§6.1.C). Dua slot pertama = layanan server (Motor/Mobil); lima
/// sisanya pintasan fitur Connect — Food (segera), Alamat, Promo, Pengaturan,
/// Profil. Riwayat dan Dompet pindah ke aksi cepat kartu saldo.
class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({
    required this.services,
    required this.onServiceSelected,
    required this.onShortcut,
  });

  final List<ServiceType> services;
  final ValueChanged<ServiceType> onServiceSelected;
  final ValueChanged<_HomeShortcut> onShortcut;  static const List<
      ({String label, IconData icon, _HomeShortcut shortcut, bool comingSoon})>
      _shortcuts = [
    (
      label: 'Food',
      icon: AppIcons.food,
      shortcut: _HomeShortcut.food,
      comingSoon: true,
    ),
    (
      label: 'Alamat',
      icon: AppIcons.locationLabel,
      shortcut: _HomeShortcut.addresses,
      comingSoon: false,
    ),
    (
      label: 'Promo',
      icon: AppIcons.promo,
      shortcut: _HomeShortcut.promo,
      comingSoon: false,
    ),
    (
      label: 'Pengaturan',
      icon: AppIcons.settings,
      shortcut: _HomeShortcut.settings,
      comingSoon: false,
    ),
    (
      label: 'Profil',
      icon: AppIcons.profile,
      shortcut: _HomeShortcut.profile,
      comingSoon: false,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        0,
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: AppSpacing.md,
          crossAxisSpacing: AppSpacing.sm,
          childAspectRatio: 0.95,
        ),
        itemCount: services.length + _shortcuts.length,
        itemBuilder: (context, index) {
          // `PressScale`: tiap tile mengecil halus 0,98 saat disentuh (§5.2).
          if (index < services.length) {
            final service = services[index];
            return PressScale(
              child: _GridTile(
                key: ValueKey('grid-${service.id}'),
                label: service.name,
                icon: _iconForService(service.id),
                available: service.available,
                onTap: () => onServiceSelected(service),
              ),
            );
          }

          final shortcut = _shortcuts[index - services.length];
          return PressScale(
            child: _GridTile(
              key: ValueKey('grid-${shortcut.shortcut.name}'),
              label: shortcut.label,
              icon: shortcut.icon,
              available: true,
              comingSoon: shortcut.comingSoon,
              onTap: () => onShortcut(shortcut.shortcut),
            ),
          );
        },
      ),
    );
  }
}

/// Ikon grid layanan.
///
/// Kuncinya adalah id layanan yang dipakai backend (`ojek`, `motor`, `car`),
/// bukan nama Indonesia-nya — id yang tidak dikenal tidak pernah tampil sebagai
/// tanda tanya lagi karena selalu punya fallback [AppIcons.help].
IconData _iconForService(String id) {
  switch (id) {
    case 'motor':
    case 'ojek':
      return AppIcons.bike;
    case 'car':
    case 'mobil':
      return AppIcons.car;
    case 'makanan':
      return AppIcons.food;
    case 'kirim':
      return AppIcons.document;
    default:
      return AppIcons.help;
  }
}

/// Satu butir grid: lingkaran + label di bawah. Layanan yang belum tersedia
/// meredup (lingkaran putih berbingkai, ikon abu) dan tidak bisa ditap.
/// [comingSoon] menempelkan lencana "Segera" kecil di kanan atas lingkaran;
/// tap tetap aktif (menampilkan pesan, bukan navigasi).
class _GridTile extends StatelessWidget {
  const _GridTile({
    super.key,
    required this.label,
    required this.icon,
    required this.available,
    this.comingSoon = false,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool available;
  final bool comingSoon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        // Lingkaran mengikuti tinggi sel yang tersedia (maks 56) supaya muat
        // di layar sempit tanpa overflow — label di bawahnya ikut terhitung.
        child: LayoutBuilder(
          builder: (context, constraints) {
            final diameter = (constraints.maxHeight - 24).clamp(28.0, 56.0);

            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: diameter,
                      height: diameter,
                      decoration: BoxDecoration(
                        color: available
                            ? AppColors.primaryLight
                            : AppColors.surface,
                        shape: BoxShape.circle,
                        border: available
                            ? null
                            : Border.all(color: AppColors.border),
                      ),
                      child: Center(
                        child: Icon(
                          icon,
                          size: diameter * 0.55,
                          color: available
                              ? AppColors.primaryDark
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (comingSoon)
                      Positioned(
                        top: -4,
                        right: -8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(
                              color: Colors.white,
                              width: 1.2,
                            ),
                          ),
                          child: const Text(
                            'Segera',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: available
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// D. Seksi "Promo Untukmu" — deretan voucher horizontal dengan kartu berikutnya
/// masih terlihat (peek), mengikuti "Best Restaurants Nearby" pada gambar (§6.1.D).
class _PromoSection extends StatelessWidget {
  const _PromoSection({
    required this.vouchers,
    required this.onSeeAll,
    required this.onRetry,
  });

  final AsyncValue<List<ApiVoucher>> vouchers;
  final VoidCallback onSeeAll;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final cardWidth = MediaQuery.sizeOf(context).width * 0.82;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Text('Promo Untukmu', style: AppTypography.sectionTitle),
        ),
        // Ganti isi (muat → galat → kosong → data) lewat crossfade, bukan
        // muncul-hilang mendadak (§5.2 "muncul/hilang panel"). Kunci memaksa
        // pergantian walau tipe widget antar-keadaan sama.
        AnimatedSwitcher(
          duration: AppMotion.of(context, AppDuration.fast),
          switchInCurve: AppCurve.standard,
          switchOutCurve: AppCurve.exit,
          child: vouchers.when(
            // Skeleton bentuk kartu (bukan spinner) selagi muat.
            loading: () => SizedBox(
              key: const ValueKey('promo-loading'),
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                itemCount: 2,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSpacing.md),
                itemBuilder: (_, _) => AppSkeleton(
                  width: cardWidth,
                  height: 108,
                  radius: AppRadius.lg,
                ),
              ),
            ),
            error: (_, _) => Padding(
              key: const ValueKey('promo-error'),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: ErrorState(
                message: 'Gagal memuat promo',
                onRetry: onRetry,
              ),
            ),
            data: (items) {
              if (items.isEmpty) {
                return Padding(
                  key: const ValueKey('promo-empty'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  child: EmptyState(
                    title: 'Belum ada promo untukmu',
                    message: 'Nanti promo baru muncul di sini.',
                    icon: AppIcons.promo,
                  ),
                );
              }

              return SizedBox(
                key: const ValueKey('promo-data'),
                height: 120,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    6,
                    AppSpacing.lg,
                    6,
                  ),
                  itemCount: items.length > 6 ? 6 : items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.md),
                  // Kartu voucher ikut mengecil halus saat disentuh (§5.2).
                  itemBuilder: (context, index) => PressScale(
                    child: _VoucherCard(
                      voucher: items[index],
                      width: cardWidth,
                      onTap: onSeeAll,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Kartu voucher bergaris gradien brand (padanan kartu foto pada gambar).
class _VoucherCard extends StatelessWidget {
  const _VoucherCard({
    required this.voucher,
    required this.width,
    required this.onTap,
  });

  final ApiVoucher voucher;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        width: width,
        height: 108,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primaryDark, AppColors.primary],
          ),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(AppIcons.tag, size: AppIconSize.sm, color: Colors.white),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  voucher.code,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              voucher.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const Spacer(),
            Text(
              formatVoucherBenefit(
                type: voucher.type,
                value: voucher.value,
                discount: voucher.discount,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Alamat tersimpan (disimpan di perangkat, lihat `features/profile`).
class _SavedLocations extends StatelessWidget {
  const _SavedLocations({
    required this.addresses,
    required this.onTap,
    required this.onManage,
  });

  final AsyncValue<List<SavedAddress>> addresses;
  final ValueChanged<SavedAddress> onTap;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final list = addresses.valueOrNull ?? const <SavedAddress>[];

    if (addresses.isLoading && list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            boxShadow: AppShadows.subtle,
          ),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    AppIcons.bookmarkAdd,
                    color: AppColors.primary,
                    size: 22,
                  ),
                  SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Belum ada alamat tersimpan',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Simpan rumah atau kantor supaya memesan jadi lebih cepat.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onManage,
                  icon: const Icon(AppIcons.add, size: 18),
                  label: const Text('Tambah alamat'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        children: [
          for (final address in list)
            // Kartu alamat mengecil halus 0,98 saat disentuh (§5.2) —
            // kartunya ber-`GestureDetector`, jadi tanpa ini tidak ada
            // umpan balik tekan sama sekali.
            PressScale(
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: GestureDetector(
                  onTap: () => onTap(address),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      boxShadow: AppShadows.subtle,
                    ),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Icon(
                            iconForAddressKind(address.kind),
                            color: AppColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                address.label,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                address.address,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          AppIcons.chevron,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
