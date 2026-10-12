import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/auth_controller.dart';

/// Layar daftar akun penumpang (`POST /api/v1/auth/register`).
///
/// Aturan validasi di sini **menyalin** skema Zod server
/// (`admin_api/src/schemas/auth.ts`) supaya pengguna tidak menunggu perjalanan
/// bolak-balik jaringan hanya untuk salah ketik; server tetap memvalidasi ulang.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  /// Sama dengan `registerCustomerSchema` di backend.
  static final _phonePattern = RegExp(r'^(\+62|62|0)8[1-9][0-9]{6,11}$');

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  /// Semua kolom formulir; dipakai untuk mendengarkan perubahan isi.
  List<TextEditingController> get _controllers => [
    _nameController,
    _emailController,
    _phoneController,
    _passwordController,
    _confirmController,
  ];

  @override
  void initState() {
    super.initState();
    // Pesan galat dari server hanya menggambarkan isi formulir saat itu. Begitu pengguna
    // memperbaiki salah satu kolom, sembunyikan supaya tidak menyesatkan.
    for (final controller in _controllers) {
      controller.addListener(_clearError);
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.removeListener(_clearError);
      controller.dispose();
    }
    super.dispose();
  }

  /// Menghapus pesan galat saat pengguna mengubah isi formulir.
  void _clearError() {
    if (_errorMessage == null) return;
    setState(() => _errorMessage = null);
  }

  /// Menyamakan format nomor sebelum dikirim: buang spasi, tanda hubung, dan tanda kurung.
  String get _normalizedPhone => _phoneController.text.replaceAll(RegExp(r'[\s\-()]'), '');

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authControllerProvider.notifier)
          .register(
            name: _nameController.text.trim(),
            email: _emailController.text.trim(),
            phone: _normalizedPhone,
            password: _passwordController.text,
          );
      // Router otomatis membawa ke beranda begitu sesi aktif.
    } on ApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Tidak bisa membuat akun. Coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Daftar akun'),
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(AppIcons.back),
          onPressed: () => context.go(AppRoutes.login),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Buat akun Connect', style: AppTypography.screenTitle),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Butuh nama, email, nomor HP, dan kata sandi. Setelah terdaftar kamu langsung masuk.',
                  style: AppTypography.supporting,
                ),

                const SizedBox(height: AppSpacing.xl),

                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(
                    labelText: 'Nama lengkap',
                    prefixIcon: Icon(AppIcons.profile),
                  ),
                  validator: (value) {
                    final name = value?.trim() ?? '';
                    if (name.isEmpty) return 'Nama wajib diisi';
                    if (name.length < 3) return 'Nama minimal 3 karakter';
                    if (name.length > 80) return 'Nama maksimal 80 karakter';
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.lg),

                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    hintText: 'nama@email.com',
                    prefixIcon: Icon(AppIcons.email),
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    if (email.isEmpty) return 'Email wajib diisi';
                    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                      return 'Format email tidak valid';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.lg),

                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  decoration: const InputDecoration(
                    labelText: 'Nomor HP',
                    hintText: '081234567890',
                    prefixIcon: Icon(AppIcons.phone),
                  ),
                  validator: (value) {
                    final phone = (value ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
                    if (phone.isEmpty) return 'Nomor HP wajib diisi';
                    if (!_phonePattern.hasMatch(phone)) {
                      return 'Gunakan nomor Indonesia, mis. 081234567890';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.lg),

                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: InputDecoration(
                    labelText: 'Kata sandi',
                    helperText: 'Minimal 8 karakter',
                    prefixIcon: const Icon(AppIcons.lock),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword ? 'Tampilkan' : 'Sembunyikan',
                      icon: Icon(
                        _obscurePassword
                            ? AppIcons.visibility
                            : AppIcons.visibilityOff,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (value) {
                    final password = value ?? '';
                    if (password.isEmpty) return 'Kata sandi wajib diisi';
                    if (password.length < 8) return 'Kata sandi minimal 8 karakter';
                    if (password.length > 128) return 'Kata sandi maksimal 128 karakter';
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.lg),

                TextFormField(
                  controller: _confirmController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: 'Ulangi kata sandi',
                    prefixIcon: Icon(AppIcons.resetPassword),
                  ),
                  validator: (value) {
                    if ((value ?? '').isEmpty) return 'Ulangi kata sandi dulu';
                    if (value != _passwordController.text) {
                      return 'Kata sandi tidak sama';
                    }
                    return null;
                  },
                ),

                // Pesan galat muncul & hilang dengan fade — bukan tempes (§6 auth).
                AnimatedSwitcher(
                  duration: AppMotion.of(context, AppDuration.fast),
                  switchInCurve: AppCurve.standard,
                  switchOutCurve: AppCurve.exit,
                  child: _errorMessage == null
                      ? null
                      : Padding(
                          key: ValueKey(_errorMessage),
                          padding: const EdgeInsets.only(top: AppSpacing.lg),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                color: AppColors.error.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  AppIcons.error,
                                  color: AppColors.error,
                                  size: 18,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.error,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),

                const SizedBox(height: AppSpacing.xl),

                AppButton(
                  label: 'Daftar',
                  loading: _submitting,
                  onPressed: _submitting ? null : _submit,
                ),

                const SizedBox(height: AppSpacing.md),

                Center(
                  child: TextButton(
                    onPressed: _submitting ? null : () => context.go(AppRoutes.login),
                    child: const Text('Sudah punya akun? Masuk'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
