import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/auth_controller.dart';

/// Layar masuk penumpang (`POST /api/v1/auth/login`).
///
/// Token disimpan di secure storage oleh [AuthController]; layar ini hanya
/// mengurus input, validasi minimum, dan menampilkan pesan error server apa adanya
/// (pesan sudah berbahasa Indonesia dari [ApiException]).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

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
          .signIn(
            email: _emailController.text,
            password: _passwordController.text,
          );
      // Navigasi ditangani `redirect` di router begitu state auth berubah.
    } on ApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Tidak bisa masuk. Coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.xxl),

                // Brand
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.primaryDark,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: const Icon(AppIcons.bike, color: Colors.white, size: 34),
                ),
                const SizedBox(height: AppSpacing.lg),

                const Text('Masuk ke Connect', style: AppTypography.screenTitle),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Pesan ojek dan pantau driver secara realtime.',
                  style: AppTypography.supporting,
                ),

                const SizedBox(height: AppSpacing.xxl),

                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    hintText: 'nama@email.com',
                    prefixIcon: Icon(AppIcons.email),
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    if (email.isEmpty) return 'Email wajib diisi';
                    if (!email.contains('@') || !email.contains('.')) {
                      return 'Format email tidak valid';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.lg),

                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  autofillHints: const [AutofillHints.password],
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Kata sandi',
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
                  validator: (value) =>
                      (value ?? '').isEmpty ? 'Kata sandi wajib diisi' : null,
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
                  label: 'Masuk',
                  loading: _submitting,
                  onPressed: _submitting ? null : _submit,
                ),

                const SizedBox(height: AppSpacing.md),

                Center(
                  child: TextButton(
                    onPressed: _submitting ? null : () => context.go(AppRoutes.register),
                    child: const Text('Belum punya akun? Daftar'),
                  ),
                ),

                const SizedBox(height: AppSpacing.lg),

                // Akun seed backend — mempercepat pengujian tanpa mengetik manual.
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Akun demo (data seed)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      const Text(
                        'ayu@example.com · dimas@example.com · nadia@example.com\n'
                        'Kata sandi: Connect#2026',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextButton(
                        onPressed: () => setState(() {
                          _emailController.text = 'ayu@example.com';
                          _passwordController.text = 'Connect#2026';
                        }),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        child: const Text('Isi otomatis akun demo'),
                      ),
                    ],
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
