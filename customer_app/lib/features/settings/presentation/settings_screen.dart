import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/data/auth_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Pengaturan'),
      ),
      body: SafeArea(
        child: ListView(
          children: [
            // Profile section
            const SizedBox(height: AppSpacing.lg),

            // User info
            Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                boxShadow: AppShadows.subtle,
              ),
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  // Avatar
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      AppIcons.profile,
                      color: AppColors.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.name ?? 'Belum masuk',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          user?.phone ?? '-',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (user != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Saldo ConnectPay ${formatRupiah(user.balance)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(
                    AppIcons.chevron,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // Settings items
            _SettingsSection(
              items: [
                _SettingsItem(
                  icon: AppIcons.profile,
                  title: 'Profil',
                  onTap: () => context.push(AppRoutes.profile),
                ),
                _SettingsItem(
                  icon: AppIcons.locationLabel,
                  title: 'Alamat tersimpan',
                  onTap: () => context.push(AppRoutes.savedAddresses),
                ),
                _SettingsItem(
                  icon: AppIcons.payment,
                  title: 'Metode pembayaran',
                  // Belum ada layar/tujuan untuk ini; jangan diam saja saat ditekan.
                  onTap: () => _notYetAvailable(context),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.md),

            _SettingsSection(
              items: [
                _SettingsItem(
                  icon: AppIcons.notifications,
                  title: 'Notifikasi',
                  onTap: () => _notYetAvailable(context),
                ),
                _SettingsItem(
                  icon: AppIcons.security,
                  title: 'Keamanan',
                  onTap: () => _notYetAvailable(context),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.md),

            _SettingsSection(
              items: [
                _SettingsItem(
                  icon: AppIcons.help,
                  title: 'Bantuan',
                  onTap: () => context.push(AppRoutes.help),
                ),
                _SettingsItem(
                  icon: AppIcons.info,
                  title: 'Tentang aplikasi',
                  onTap: () => context.push(AppRoutes.about),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.xl),

            // Logout button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: GestureDetector(
                onTap: () => _confirmLogout(context, ref),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        AppIcons.logout,
                        color: AppColors.error,
                        size: 20,
                      ),
                      SizedBox(width: AppSpacing.sm),
                      Text(
                        'Logout',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }

  /// Keluar = mencabut refresh token di server, lalu menghapus token lokal.
  /// Router otomatis membawa pengguna kembali ke layar login.  
  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari Connect?'),
        content: const Text('Kamu perlu masuk lagi untuk memesan.'),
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

/// Baris yang tidak punya tujuan (masih "Belum aktif"). Diam saja saat ditekan membuat
/// pengguna menduga aplikasinya menggantung; pesan singkat ini menjelaskan keadaannya.
void _notYetAvailable(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Fitur ini belum tersedia.')),
  );
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.items});

  final List<_SettingsItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.subtle,
      ),
      child: Column(
        children: items.asMap().entries.map((entry) {
          final index = entry.key;
          final item = entry.value;
          final isLast = index == items.length - 1;

          return Column(
            children: [
              // `Material` transparan supaya latar & efek ketukan ListTile tidak
              // tertutup DecoratedBox milik kartu.
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  leading: Icon(
                    item.icon,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                  title: Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  trailing: const Icon(
                    AppIcons.chevron,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                  onTap: item.onTap,
                ),
              ),
              if (!isLast)
                const Divider(
                  height: 1,
                  indent: 56,
                  color: AppColors.border,
                ),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _SettingsItem {
  const _SettingsItem({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
}
