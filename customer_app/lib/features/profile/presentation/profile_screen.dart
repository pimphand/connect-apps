import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/data/auth_controller.dart';
import '../../home/data/home_data.dart';

/// Layar Profil: data diri penumpang dengan nama & telepon yang bisa disunting.
///
/// Email ditampilkan sebagai baris tetap — ia identitas masuk, dan menggantinya adalah alur
/// lain (butuh verifikasi alamat baru). Yang dikirim ke server hanya nama dan telepon.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  /// Sama dengan `updateCustomerProfileSchema` di server; divalidasi di sini lebih dulu supaya
  /// pengguna tidak menunggu perjalanan ke server untuk kesalahan isian yang jelas.
  static final _phonePattern = RegExp(r'^(\+62|62|0)8[1-9][0-9]{6,11}$');

  final _name = TextEditingController();
  final _phone = TextEditingController();

  String? _nameError;
  String? _phoneError;
  bool _saving = false;
  bool _seeded = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  /// Isi kolom sekali dari profil yang sudah diketahui, lalu biarkan pengguna menyuntingnya.
  void _seedIfNeeded(ApiCustomerProfile user) {
    if (_seeded) return;
    _name.text = user.name;
    _phone.text = user.phone;
    _seeded = true;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();

    final nameError = name.length < 3 ? 'Nama minimal 3 karakter.' : null;
    final phoneError = _phonePattern.hasMatch(phone)
        ? null
        : 'Nomor telepon Indonesia tidak valid.';

    setState(() {
      _nameError = nameError;
      _phoneError = phoneError;
    });
    if (nameError != null || phoneError != null) return;

    setState(() => _saving = true);

    try {
      await ref.read(authControllerProvider.notifier).updateProfile(name: name, phone: phone);
      // Beranda memuat profilnya sendiri; disamakan supaya namanya tidak tertinggal versi lama.
      ref.invalidate(homeProfileProvider);
      if (mounted) _showMessage('Profil tersimpan');
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('Tidak bisa menyimpan profil. Coba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (user != null) _seedIfNeeded(user);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Profil')),
      body: SafeArea(
        child: user == null
            ? const Center(child: Text('Belum masuk', style: AppTypography.supporting))
            : ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  _ProfileHeader(name: user.name, email: user.email),
                  const SizedBox(height: AppSpacing.xl),

                  const Text('Data diri', style: AppTypography.sectionTitle),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _name,
                    labelText: 'Nama',
                    prefixIcon: Icons.person_outline,
                    errorText: _nameError,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: _phone,
                    labelText: 'Nomor telepon',
                    prefixIcon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    errorText: _phoneError,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton(label: 'Simpan', onPressed: _save, loading: _saving),

                  const SizedBox(height: AppSpacing.xl),
                  const Text('Akun', style: AppTypography.sectionTitle),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _InfoRow(
                          icon: Icons.mail_outline,
                          label: 'Email',
                          value: user.email,
                        ),
                        _InfoRow(
                          icon: Icons.verified_user_outlined,
                          label: 'Status akun',
                          value: _statusLabel(user.status),
                        ),
                        _InfoRow(
                          icon: Icons.account_balance_wallet_outlined,
                          label: 'Saldo ConnectPay',
                          value: formatRupiah(user.balance),
                        ),
                        _InfoRow(
                          icon: Icons.event_outlined,
                          label: 'Bergabung sejak',
                          value: formatDate(user.createdAt),
                          last: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
      ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
  'active' => 'Aktif',
  'blocked' => 'Diblokir',
  _ => status,
};

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.name, required this.email});

  final String name;
  final String email;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    // `runes` aman untuk nama ber-emoji/beraksen; `substring(0, 1)` bisa membelah pasangan
    // surrogate lalu menghasilkan karakter rusak.
    final initial = trimmed.isEmpty ? '?' : String.fromCharCode(trimmed.runes.first).toUpperCase();

    return Row(
      children: [
        Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.primaryLight,
            shape: BoxShape.circle,
          ),
          child: Text(
            initial,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDark,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: AppTypography.screenTitle),
              const SizedBox(height: AppSpacing.xs),
              Text(email, style: AppTypography.supporting),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.textSecondary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        if (!last) const Divider(height: 1, indent: 52, color: AppColors.border),
      ],
    );
  }
}
