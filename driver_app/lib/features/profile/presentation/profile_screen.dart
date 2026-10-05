import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/app_router.dart';
import '../../../core/models/driver_models.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/data/auth_controller.dart';
import '../widgets/document_upload_card.dart';
import '../widgets/driver_avatar.dart';

/// Profil driver (§10.6): data diri, kendaraan, status akun, dan verifikasi dokumen.
///
/// Isinya dari `GET /api/v1/driver/me` yang sudah dipulihkan saat sesi dimuat, jadi layar ini
/// tidak meminta apa pun saat dibuka. Tarik-untuk-menyegarkan disediakan untuk kasus admin baru
/// menyetujui dokumen sementara aplikasi sudah terbuka.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(currentDriverProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Profil'),
        actions: [
          IconButton(
            tooltip: 'Pengaturan',
            onPressed: () => context.push(AppRoutes.settings),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: detail == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : RefreshIndicator(
              onRefresh: () => ref.read(authControllerProvider.notifier).refreshProfile(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  _IdentityCard(profile: detail.profile),
                  const SizedBox(height: AppSpacing.md),
                  _AccountStatusCard(profile: detail.profile),
                  const SizedBox(height: AppSpacing.md),
                  _VehicleCard(profile: detail.profile),
                  const SizedBox(height: AppSpacing.md),
                  _StatsCard(detail: detail),
                  const SizedBox(height: AppSpacing.md),
                  const DocumentUploadCard(
                    description:
                        'KTP, SIM, dan STNK kamu. Ganti bila ditolak admin atau sudah '
                        'kedaluwarsa; yang sudah terverifikasi tidak lagi muncul di sini.',
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  const _LogoutButton(),
                ],
              ),
            ),
    );
  }
}

/// Kartu identitas — **tanpa** kemampuan mengganti foto.
///
/// Foto profil adalah penanda identitas yang dipakai penumpang untuk mencocokkan orang yang
/// datang dengan yang terdaftar, jadi yang menentukannya adalah admin lewat dashboard. Aplikasi
/// hanya menampilkannya (`GET /api/v1/driver/me/photo`), dan itu disebutkan di kartunya supaya
/// driver tidak mencari tombol yang memang tidak ada.
class _IdentityCard extends ConsumerWidget {
  const _IdentityCard({required this.profile});

  final DriverProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              DriverAvatar(name: profile.name, photoUrl: profile.photoUrl, size: 64),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name.isEmpty ? 'Nama belum diisi' : profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      profile.phone.isEmpty ? '-' : profile.phone,
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                    if (profile.createdAt != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Bergabung ${formatDate(profile.createdAt)}',
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1, color: AppColors.border),
          Text(
            profile.photoUrl == null
                ? 'Foto profil belum ada. Admin akan memasangnya saat verifikasi.'
                : 'Foto profil diatur admin. Hubungi admin kalau perlu diganti.',
            style: AppTypography.supporting,
          ),
        ],
      ),
    );
  }
}

/// Status akun beserta artinya — driver sering bingung kenapa tidak bisa Online,
/// jadi alasannya ditulis di tempat yang sama dengan statusnya.
class _AccountStatusCard extends StatelessWidget {
  const _AccountStatusCard({required this.profile});

  final DriverProfile profile;

  @override
  Widget build(BuildContext context) {
    final (color, description) = switch (profile.status) {
      DriverAccountStatus.active => (
        AppColors.primary,
        'Akunmu terverifikasi. Kamu bisa Online dan menerima order.',
      ),
      DriverAccountStatus.pending => (
        AppColors.warning,
        'Dokumenmu masih ditinjau admin. Kamu belum bisa Online atau menerima order.',
      ),
      DriverAccountStatus.suspended => (AppColors.error, 'Akunmu ditangguhkan. Hubungi admin.'),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Status akun', style: AppTypography.sectionTitle),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  driverAccountStatusLabel(profile.status),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(description, style: AppTypography.supporting),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Icon(
                profile.isOnline ? Icons.wifi_tethering : Icons.wifi_tethering_off,
                size: 15,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                profile.isOnline ? 'Online' : 'Offline',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.profile});

  final DriverProfile profile;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kendaraan', style: AppTypography.sectionTitle),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Icon(
                profile.vehicleType == 'car' ? Icons.directions_car : Icons.two_wheeler,
                size: 18,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  // Jenisnya ditampilkan dari server — bukan ditebak dari platnya. Nilai tak
                  // dikenal ditampilkan apa adanya supaya tidak menyembunyikan salah data.
                  switch (profile.vehicleType) {
                    '' => 'Motor',
                    'motor' => 'Motor',
                    'car' => 'Mobil',
                    _ => profile.vehicleType,
                  },
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  profile.plateNumber.isEmpty ? 'Nomor polisi belum ada' : profile.plateNumber,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.detail});

  final DriverDetail detail;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: _Stat(
              label: 'Perjalanan selesai',
              value: '${detail.completedOrders}',
              color: AppColors.primaryDark,
            ),
          ),
          Container(width: 1, height: 44, color: AppColors.border),
          Expanded(
            child: _Stat(
              label: 'Dibatalkan',
              value: '${detail.cancelledOrders}',
              color: AppColors.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

/// Keluar = mencabut refresh token di server, menghapus token lokal, lalu router sendiri
/// yang membawa layar kembali ke Login.
class _LogoutButton extends ConsumerWidget {
  const _LogoutButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppButton(
      label: 'Keluar',
      variant: AppButtonVariant.danger,
      icon: Icons.logout,
      onPressed: () => _confirmLogout(context, ref),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari Connect Driver?'),
        content: const Text(
          'Kamu tidak akan menerima order sampai masuk lagi. Selesaikan perjalanan yang '
          'masih berjalan dulu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Keluar', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(authControllerProvider.notifier).signOut();
  }
}
