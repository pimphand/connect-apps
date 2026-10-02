import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/location/location_service.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../profile/data/saved_address.dart';
import '../../profile/data/saved_addresses_data.dart';
import '../../profile/presentation/saved_address_ui.dart';
import '../data/home_data.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(homeProfileProvider);
    final services = ref.watch(homeServicesProvider);
    final savedAddresses = ref.watch(savedAddressesProvider);

    // Header memakai lokasi penumpang saat ini (GPS + reverse geocode), bukan
    // nama kota yang dipatok di kode. `null` = izin ditolak/GPS mati.
    final currentLocation = ref.watch(currentLocationProvider);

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
            // Header with dark green background
            SliverToBoxAdapter(
              child: _HomeHeader(
                greeting: greetingFor(DateTime.now()),
                name: profile.valueOrNull?.name,
                location: currentLocation.isLoading
                    ? 'Mencari lokasi…'
                    : (currentLocation.valueOrNull?.label ?? 'Lokasi saat ini'),
                onProfileTap: () => context.go(AppRoutes.settings),
              ),
            ),

            // Promo banner
            const SliverToBoxAdapter(child: _PromoBanner()),

            // ConnectPay wallet card (saldo dari GET /api/v1/me)
            SliverToBoxAdapter(
              child: _WalletCard(
                balance: profile.valueOrNull?.balance,
                loading: profile.isLoading,
                errorMessage: profile.hasError ? 'Gagal memuat saldo' : null,
                onRetry: () => ref.invalidate(homeProfileProvider),
                onTopUp: () => context.push(AppRoutes.topUp),
              ),
            ),

            // Section title: Layanan
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xl,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Text('Layanan', style: AppTypography.sectionTitle),
              ),
            ),

            // Service grid
            SliverToBoxAdapter(
              child: _ServiceGrid(
                services: services,
                selectedServiceId: null,
                onServiceSelected: (service) {
                  if (!service.available) return;
                  context.push(
                    AppRoutes.booking,
                    extra: BookingArguments(serviceId: service.id),
                  );
                },
              ),
            ),

            // Section title: Lokasi Tersimpan
            const SliverToBoxAdapter(
              child: Padding(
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
            ),

            // Alamat tersimpan (disimpan di perangkat; lihat `features/profile`)
            SliverToBoxAdapter(
              child: _SavedLocations(
                addresses: savedAddresses,
                // Pintasan lokasi memakai layanan yang benar-benar ada di beranda —
                // kalau tidak, halaman ini memesan layanan yang tidak ia tawarkan.
                onTap: (address) => context.push(
                  AppRoutes.booking,
                  extra: BookingArguments(
                    serviceId: 'motor',
                    destination: address.toApiLocation(),
                  ),
                ),
                onManage: () => context.push(AppRoutes.savedAddresses),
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
}

// Header widget with dark green background
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.greeting,
    required this.location,
    required this.onProfileTap,
    this.name,
  });

  final String greeting;
  final String location;
  final String? name;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(AppRadius.xxl),
          bottomRight: Radius.circular(AppRadius.xxl),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: greeting + profile
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null ? greeting : '$greeting, $name',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            location,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        const Icon(
                          Icons.keyboard_arrow_down,
                          color: Colors.white,
                          size: 20,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Profile button
              GestureDetector(
                onTap: onProfileTap,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.person, color: Colors.white, size: 24),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Promo banner widget
class _PromoBanner extends StatelessWidget {
  const _PromoBanner();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        0,
      ),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            // Text content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CONNECT',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Pesan ojek, tarif tampil\nsebelum kamu memesan.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: Colors.white,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            // Motorcycle icon
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: const Icon(
                Icons.two_wheeler,
                color: Colors.white,
                size: 48,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Wallet / ConnectPay card
class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.balance,
    required this.loading,
    required this.onRetry,
    required this.onTopUp,
    this.errorMessage,
  });

  final int? balance;
  final bool loading;
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback onTopUp;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        0,
      ),
      child: ConnectPayCard(
        balance: balance,
        loading: loading,
        errorMessage: errorMessage,
        onRetry: onRetry,
        onTopUp: onTopUp,
      ),
    );
  }
}

class ConnectPayCard extends StatelessWidget {
  const ConnectPayCard({
    super.key,
    this.balance,
    this.loading = false,
    this.errorMessage,
    this.onRetry,
    this.onTopUp,
  });

  final int? balance;
  final bool loading;
  final String? errorMessage;
  final VoidCallback? onRetry;

  /// Membuka layar isi saldo (`/topup`). `null` = kartu dipakai tanpa aksi itu.
  final VoidCallback? onTopUp;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 96,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(
        children: [
          // Wallet icon
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF7EE),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.account_balance_wallet,
              color: Color(0xFF00C853),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          // Label + Saldo.
          // `Expanded` supaya kolom ini yang menyusut di layar sempit — kalau tidak,
          // baris kartu meluber (RenderFlex overflow) di ponsel kecil.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'CONNECTPAY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: Color(0xFF9E9E9E),
                  ),
                ),
                const SizedBox(height: 4),
                if (loading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Text(
                    balance == null ? '—' : formatRupiah(balance!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.black87,
                    ),
                  ),
                if (errorMessage != null)
                  GestureDetector(
                    onTap: onRetry,
                    child: Text(
                      errorMessage!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: AppColors.error),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Satu tombol saja: "Isi saldo". "Bayar" dan "Lainnya" dulu ikut tampil tetapi
          // hanya `_noop` — tidak ada yang terjadi saat ditekan. Tombol yang tidak membawa ke
          // mana-mana lebih buruk daripada tidak ada tombol, jadi keduanya dibuang alih-alih
          // dibiarkan menunggu fitur.
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ActionButton(
                icon: Icons.add,
                label: 'Isi saldo',
                bgColor: const Color(0xFF00C853),
                iconColor: Colors.white,
                onTap: onTopUp ?? _noop,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bgColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 46,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFF9E9E9E),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Service grid
class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({
    required this.services,
    required this.selectedServiceId,
    required this.onServiceSelected,
  });

  final List<ServiceType> services;
  final String? selectedServiceId;
  final ValueChanged<ServiceType> onServiceSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: AppSpacing.md,
          crossAxisSpacing: AppSpacing.md,
          childAspectRatio: 1.65,
        ),
        itemCount: services.length,
        itemBuilder: (context, index) {
          final service = services[index];

          return _ServiceCard(
            service: service,
            onTap: () => onServiceSelected(service),
          );
        },
      ),
    );
  }
}

/// Ikon kartu layanan.
///
/// Kuncinya adalah id layanan yang dipakai backend (`ojek`, `motor`, `car`),
/// bukan nama Indonesia-nya — sebelumnya `motor` dan `car` tidak punya cabang di
/// sini sehingga kartunya muncul dengan ikon tanda tanya.
IconData _iconForService(String id) {
  switch (id) {
    case 'motor':
    case 'ojek':
      return Icons.two_wheeler;
    case 'car':
    case 'mobil':
      return Icons.directions_car;
    case 'makanan':
      return Icons.restaurant;
    case 'kirim':
      return Icons.description;
    default:
      return Icons.help_outline;
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, required this.onTap});

  final ServiceType service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final available = service.available;

    // Colors
    final cardBg = available ? const Color(0xFF4CAF50) : AppColors.surface;
    final borderColor = const Color(0xFFEAEAEA);
    final iconBg = available
        ? const Color(0xFF3D9B41)
        : const Color(0xFFEAF7EE);
    final iconColor = available ? Colors.white : const Color(0xFF4CAF50);
    final titleColor = available ? Colors.white : AppColors.textPrimary;
    final descColor = available
        ? Colors.white.withValues(alpha: 0.85)
        : AppColors.textSecondary;

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          // Card body
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: available ? cardBg : borderColor,
                width: 1,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                // Icon box
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _iconForService(service.id),
                    color: iconColor,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 8),
                // Text
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        service.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        service.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: descColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // SEGERA badge for unavailable services
          if (!available)
            Positioned(
              top: -2,
              right: 0,
              child: Container(
                height: 22,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(7),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'SEGERA',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
        ],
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
                  Icon(Icons.bookmark_add_outlined, color: AppColors.primary, size: 22),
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
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onManage,
                  icon: const Icon(Icons.add, size: 18),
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
            Padding(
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
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Placeholder untuk aksi kartu saldo yang belum punya layar (pindai QR dan menu lainnya).
/// Referensi fungsi top-level ini `const` sehingga `ActionButton` tetap bisa dibuat const;
/// aksi "Isi saldo" tidak lagi memakainya karena sudah menuju `/topup`.
void _noop() {}
