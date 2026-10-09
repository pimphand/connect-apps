import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/auth/google_sign_in_service.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/auth_controller.dart';

/// Sembunyikan/tampilkan tombol "Masuk dengan Google" di layar masuk.
///
/// Sekarang **mati** (default `false`): tombolnya disembunyikan sementara selama kredensial
/// OAuth di Firebase Console belum beres (SHA-1 terdaftar + `google-services.json` yang
/// sudah memuat `oauth_client`) — supaya driver tidak melihat pilihan yang belum tentu
/// jalan. Seluruh kode dan uji alurnya tetap ada; nyalakan kembali dengan mengubah nilai
/// bawaan di bawah (uji memakai override provider ini).
final googleLoginVisibleProvider = Provider<bool>((_) => false);

/// Layar masuk driver (`POST /api/v1/driver/auth/login`).
///
/// Driver masuk dengan **nomor telepon + kata sandi** (§6 dokumen driver). Akun bisa dibuat
/// admin, atau didaftarkan sendiri lewat tautan "Daftar" di bawah — keduanya berakhir di
/// verifikasi dokumen yang sama.
///
/// Semua cabang kegagalan ditampilkan dari `error.code`, bukan dari teks pesannya (§7.1):
/// kode tidak berubah walau kata-katanya diperhalus server.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;

  /// Progres tombol Google — sengaja terpisah dari [_submitting] supaya spinner yang muncul
  /// selalu menunjuk tombol yang ditekan, sementara keduanya tetap saling mengunci.
  bool _googleSubmitting = false;

  String? _errorMessage;
  String? _errorCode;

  /// Sisa waktu tunggu dari `ACCOUNT_LOCKED`/`RATE_LIMITED` (detik). Selama > 0 tombol
  /// Masuk dinonaktifkan supaya percobaan berikutnya tidak menambah hitungan gagal.
  int _retryAfterSeconds = 0;

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || _retryAfterSeconds > 0) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
      _errorCode = null;
    });

    try {
      await ref
          .read(authControllerProvider.notifier)
          .signIn(phone: _phoneController.text, password: _passwordController.text);
      // Navigasi ditangani `redirect` di router begitu state auth berubah.
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _messageFor(error);
        _errorCode = error.code;
        _retryAfterSeconds = _retryAfterFrom(error);
      });
      if (_retryAfterSeconds > 0) _startCountdown();
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Tidak bisa masuk. Coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _startCountdown() {
    Future<void>.delayed(const Duration(seconds: 1), () {
      if (!mounted || _retryAfterSeconds == 0) return;
      setState(() => _retryAfterSeconds--);
      _startCountdown();
    });
  }

  /// Alur masuk lewat Google (`POST /api/v1/driver/auth/google`).
  ///
  /// Bercabang pada keadaan, bukan teks pesan (§7.1):
  ///
  /// * pengguna membatalkan pemilihan akun → diam, tidak ada pesan;
  /// * `GOOGLE_PROFILE_REQUIRED` → akun Google belum punya baris driver, jadi formulir
  ///   pendaftaran dibuka (isi awalnya nama/email Google) lalu permintaannya diulang di sana;
  /// * kode lain → pesan server dipasang di panel galat yang sama dengan login telepon.
  Future<void> _submitWithGoogle() async {
    if (_submitting || _googleSubmitting || _retryAfterSeconds > 0) return;

    setState(() {
      _googleSubmitting = true;
      _errorMessage = null;
      _errorCode = null;
    });

    try {
      final result = await ref.read(googleSignInServiceProvider).signIn();

      try {
        await ref
            .read(authControllerProvider.notifier)
            .signInWithGoogle(idToken: result.idToken);
        // Navigasi ditangani `redirect` router begitu state auth berubah.
      } on ApiException catch (error) {
        if (!mounted) return;

        if (error.code == 'GOOGLE_PROFILE_REQUIRED') {
          await context.push(AppRoutes.registerGoogle, extra: result);
          return;
        }

        setState(() {
          _errorMessage = _messageFor(error);
          _errorCode = error.code;
          _retryAfterSeconds = _retryAfterFrom(error);
        });
        if (_retryAfterSeconds > 0) _startCountdown();
      }
    } on GoogleSignInCanceledException {
      // Dibataskan pengguna: bukan galat, jadi tidak ada yang perlu ditampilkan.
    } on GoogleSignInNotConfiguredException {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Login Google belum aktif di aplikasi ini. Gunakan nomor telepon.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Tidak bisa masuk dengan Google. Coba lagi.');
    } finally {
      if (mounted) setState(() => _googleSubmitting = false);
    }
  }

  /// Pesan server dipakai apa adanya (sudah bahasa Indonesia dan lebih spesifik), kecuali
  /// untuk keadaan yang butuh arahan tambahan bagi driver.
  String _messageFor(ApiException error) => switch (error.code) {
    'LOGIN_FAILED' => 'Nomor telepon atau kata sandi salah',
    'ACCOUNT_LOCKED' => 'Terlalu banyak percobaan gagal. Coba lagi sebentar lagi.',
    'RATE_LIMITED' => 'Terlalu banyak percobaan dari jaringan ini. Tunggu sebentar.',
    'DRIVER_SUSPENDED' => 'Akunmu ditangguhkan. Hubungi admin untuk keterangan.',
    'DRIVER_NOT_ACTIVE' => 'Akunmu belum aktif. Hubungi admin untuk verifikasi.',
    // Nomor sudah dipakai akun lain — muncul saat mendaftar lewat Google dengan nomor
    // yang terdaftar (server sengaja tidak menautkan keduanya, lihat `auth.service.ts`).
    'PHONE_TAKEN' => 'Nomor ini sudah terdaftar. Masuk dengan nomor tersebut.',
    'GOOGLE_SIGNIN_UNAVAILABLE' => 'Login Google belum aktif. Gunakan nomor telepon.',
    _ => error.message,
  };

  int _retryAfterFrom(ApiException error) {
    final fromError = int.tryParse(error.retryAfterSeconds ?? '');
    if (fromError != null) return fromError;
    if (error.code == 'ACCOUNT_LOCKED') return 60;
    return 0;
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

                // Logo Connect, bukan ikon Material: satu-satunya penanda brand di
                // layar ini, jadi tempatnya di atas sebelum apa pun yang bisa dibaca.
                // Latarnya dibuat kartu putih supaya logo (yang berlatarbelakang putih)
                // tidak terlihat sebagai kotak di atas latar `AppColors.background`.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Image.asset(
                    'assets/images/logo.png',
                    width: 152,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                const Text('Masuk sebagai driver', style: AppTypography.screenTitle),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Terima order ojek di sekitarmu dan jalankan perjalanan dari sini.',
                  style: AppTypography.supporting,
                ),

                const SizedBox(height: AppSpacing.xxl),

                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Nomor telepon',
                    hintText: '08123456789',
                    prefixIcon: Icon(Icons.phone_android),
                  ),
                  validator: (value) {
                    final phone = (value ?? '').trim();
                    if (phone.isEmpty) return 'Nomor telepon wajib diisi';

                    // Cerminan pola server: +62/62/0 diikuti 8 dan 6–11 angka lagi.
                    final valid = RegExp(r'^(\+62|62|0)8[1-9][0-9]{6,11}$').hasMatch(phone);
                    return valid ? null : 'Format nomor tidak valid';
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
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword ? 'Tampilkan' : 'Sembunyikan',
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (value) {
                    final password = value ?? '';
                    if (password.isEmpty) return 'Kata sandi wajib diisi';
                    if (password.length < 8) return 'Kata sandi minimal 8 karakter';
                    return null;
                  },
                ),

                if (_errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _ErrorPanel(
                    message: _errorMessage!,
                    // Akun ditangguhkan/belum aktif bukan kesalahan ketik: arahkan ke bantuan,
                    // jangan biarkan driver mencoba sandi berulang kali.
                    hint: _errorCode == 'DRIVER_SUSPENDED' || _errorCode == 'DRIVER_NOT_ACTIVE'
                        ? 'Hubungi admin lewat kanal dukungan untuk menyelesaikannya.'
                        : null,
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                AppButton(
                  label: _retryAfterSeconds > 0
                      ? 'Tunggu ${_retryAfterSeconds}s'
                      : 'Masuk',
                  loading: _submitting,
                  onPressed: _submitting ||
                          _googleSubmitting ||
                          _retryAfterSeconds > 0
                      ? null
                      : _submit,
                ),

                // Pilihan kedua (masuk dengan akun Google) — disembunyikan sementara lewat
                // [googleLoginVisibleProvider] selama kredensial OAuth belum beres.
                if (ref.watch(googleLoginVisibleProvider)) ...[
                  const SizedBox(height: AppSpacing.lg),

                  Row(
                    children: [
                      const Expanded(child: Divider(color: AppColors.border)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                        child: Text(
                          'atau',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ),
                      const Expanded(child: Divider(color: AppColors.border)),
                    ],
                  ),

                  const SizedBox(height: AppSpacing.lg),

                  // Akun yang sudah terdaftar langsung masuk; yang belum diminta melengkapi
                  // data kendaraan sekali di layar berikut.
                  AppButton(
                    label: 'Masuk dengan Google',
                    variant: AppButtonVariant.outlined,
                    icon: Icons.g_mobiledata,
                    loading: _googleSubmitting,
                    onPressed: _submitting || _googleSubmitting || _retryAfterSeconds > 0
                        ? null
                        : _submitWithGoogle,
                  ),
                ],

                const SizedBox(height: AppSpacing.lg),

                Center(
                  child: TextButton(
                    onPressed: () => context.push(AppRoutes.register),
                    child: const Text('Belum punya akun? Daftar sekarang'),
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

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, this.hint});

  final String message;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(fontSize: 13, color: AppColors.error),
                ),
                if (hint != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    hint!,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
