import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../profile/widgets/document_upload_card.dart';
import '../data/auth_controller.dart';

/// Layar yang menggantikan seluruh aplikasi saat akun driver belum bisa bekerja:
/// `pending` (menunggu verifikasi) dan `suspended` (ditangguhkan) — §10.3.
///
/// Router yang menjaga keduanya (`redirect` di `app_router.dart`), jadi layar ini tidak perlu
/// memeriksa ulang status — ia hanya menjelaskan keadaan dan memberi satu jalan keluar yang
/// jelas: menunggu dengan memeriksa ulang, atau keluar.
class AccountStatusScreen extends ConsumerWidget {
  const AccountStatusScreen({super.key, required this.status});

  final DriverAccountStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = status == DriverAccountStatus.pending;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(pending ? 'Menunggu verifikasi' : 'Akun ditangguhkan'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      pending ? Icons.hourglass_top : Icons.block,
                      size: 22,
                      color: pending ? AppColors.warning : AppColors.error,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        pending ? 'Dokumen sedang ditinjau' : 'Akunmu tidak aktif',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  pending
                      ? 'Admin sedang memeriksa dokumenmu. Setelah disetujui, kamu bisa '
                            'menyalakan Online dan mulai menerima order. Sampai itu terjadi, '
                            'sakelar Online memang sengaja dimatikan.'
                      : 'Akun ini ditangguhkan sehingga tidak bisa menerima order. '
                            'Hubungi admin untuk keterangan; setelah dipulihkan, masuk kembali '
                            'lewat layar masuk.',
                  style: AppTypography.supporting,
                ),
              ],
            ),
          ),

          if (pending) ...[
            const SizedBox(height: AppSpacing.md),
            // Unggah dokumen hidup di sinilah untuk driver baru: router menahan akun
            // `pending` di layar ini, jadi kalau tombolnya tidak ada di sini, tidak ada
            // cara sama sekali untuk melengkapi KTP/SIM/STNK.
            const DocumentUploadCard(
              description: 'Unggah KTP, SIM, dan STNK agar admin bisa memverifikasi akunmu.',
            ),
          ],

          const SizedBox(height: AppSpacing.xl),

          if (pending)
            AppButton(
              label: 'Periksa status',
              icon: Icons.refresh,
              variant: AppButtonVariant.outlined,
              onPressed: () => ref.read(authControllerProvider.notifier).refreshProfile(),
            )
          else
            AppButton(
              label: 'Keluar',
              variant: AppButtonVariant.danger,
              icon: Icons.logout,
              onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            ),
        ],
      ),
    );
  }
}

