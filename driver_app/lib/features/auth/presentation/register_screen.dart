import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/google_sign_in_service.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/auth_controller.dart';

/// Pendaftaran driver dari aplikasi (`POST /api/v1/driver/auth/register`).
///
/// Akun yang dibuat berstatus **pending** sampai dokumennya diverifikasi admin — dan sesinya
/// langsung diberikan, jadi begitu formulir ini selesai, driver dibawa ke layar menunggu
/// verifikasi yang lengkap dengan tombol unggah KTP/SIM/STNK. Tidak ada langkah perantara
/// "masuk lagi".
///
/// Jenis kendaraan dipilih (motor atau mobil) karena ia menentukan layanan yang bisa diterima
/// driver — server mencocokkan order ke kendaraan sebelum menawarkannya. Plat dinormalkan
/// server (huruf besar, tanpa spasi), tetapi di sini huruf besar sudah dipaksakan supaya yang
/// tampil sama dengan yang tersimpan.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.google});

  /// Terisi kalau formulir ini adalah **kelanjutan masuk Google** (`GOOGLE_PROFILE_REQUIRED`):
  /// server belum membuat baris driver karena data kendaraannya belum ada, dan layar ini
  /// yang melengkapinya. Tanpa ini, formulirnya adalah pendaftaran biasa dengan kata sandi.
  final GoogleSignInResult? google;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _plateController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  /// Jenis kendaraan yang dipilih: `motor` (bawaan) atau `car`. Nilainya masuk apa adanya ke
  /// `vehicle_type` di server, yang divalidasi terhadap `VEHICLE_TYPES`.
  String _vehicleType = 'motor';

  /// Sisa waktu tunggu dari `RATE_LIMITED` (detik); selama > 0 tombol Daftar dimatikan.
  int _retryAfterSeconds = 0;

  /// Semua kolom formulir; dipakai untuk mendengarkan perubahan isi.
  List<TextEditingController> get _controllers => [
    _nameController,
    _phoneController,
    _plateController,
    _passwordController,
    _confirmController,
  ];

  @override
  void initState() {
    super.initState();

    // Pendaftaran lewat Google: nama dari akun Google jadi isi awal, tetapi tetap bisa
    // diperbaiki — yang dipakai adalah ketikan terakhir, bukan data Google.
    final googleName = widget.google?.name?.trim();
    if (googleName != null && googleName.isNotEmpty) _nameController.text = googleName;

    // Pesan galat dari server hanya menggambarkan isi formulir saat itu. Begitu pengguna
    // memperbaiki salah satu kolom, sembunyikan supaya tidak menyesatkan. Hitung mundur
    // `RATE_LIMITED` sengaja tidak direset: mengubah ketikan tidak menghapus batas server.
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

  Future<void> _submit() async {
    if (_submitting || _retryAfterSeconds > 0) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final google = widget.google;

      if (google == null) {
        await ref
            .read(authControllerProvider.notifier)
            .register(
              name: _nameController.text,
              phone: _phoneController.text,
              password: _passwordController.text,
              plateNumber: _plateController.text,
              vehicleType: _vehicleType,
            );
      } else {
        // Kelanjutan masuk Google: permintaan yang sama seperti di layar login, kini
        // lengkap dengan data kendaraan sehingga baris driver `pending` bisa dibuat.
        await ref
            .read(authControllerProvider.notifier)
            .signInWithGoogle(
              idToken: google.idToken,
              name: _nameController.text,
              phone: _phoneController.text,
              plateNumber: _plateController.text,
              vehicleType: _vehicleType,
            );
      }
      // Navigasi ditangani `redirect` router begitu state auth berubah (ke layar menunggu
      // verifikasi, karena akun baru berstatus `pending`).
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _messageFor(error);
        _retryAfterSeconds = error.code == 'RATE_LIMITED'
            ? (int.tryParse(error.retryAfterSeconds ?? '') ?? 60)
            : 0;
      });
      if (_retryAfterSeconds > 0) _startCountdown();
    } catch (_) {
      if (mounted) setState(() => _errorMessage = 'Pendaftaran gagal. Coba lagi.');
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

  /// Bercabang pada `error.code`, bukan teks pesan (§7.1): kode tidak berubah walau kata-kata
  /// server diperhalus. Pesan server dipakai apa adanya untuk kode yang belum dikenal.
  String _messageFor(ApiException error) => switch (error.code) {
    'PHONE_TAKEN' => 'Nomor ini sudah terdaftar. Coba masuk, atau pakai nomor lain.',
    'RATE_LIMITED' => 'Terlalu banyak percobaan dari jaringan ini. Tunggu sebentar.',
    _ => error.message,
  };

  @override
  Widget build(BuildContext context) {
    // Mode Google: formulir hanya melengkapi data yang belum dimiliki akun Google
    // (telepon + kendaraan); kata sandinya tidak diminta karena pemiliknya masuk lewat Google.
    final google = widget.google;
    final googleEmail = google?.email;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(google == null ? 'Daftar sebagai driver' : 'Lengkapi pendaftaran'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  google == null ? 'Buat akun driver' : 'Lengkapi pendaftaran',
                  style: AppTypography.screenTitle,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  google == null
                      ? 'Isi data di bawah, lalu unggah KTP, SIM, dan STNK. Setelah admin '
                            'memverifikasinya, kamu bisa Online dan mulai menerima order.'
                      : 'Satu langkah lagi: nomor telepon dan kendaraanmu. Setelah admin '
                            'memverifikasi dokumen, kamu bisa Online dan mulai menerima order.',
                  style: AppTypography.supporting,
                ),

                // Email Google yang dipakai: pengingat identitas masuk, sekaligus
                // penjelasan mengapa kolom kata sandi tidak ada di formulir ini.
                if (googleEmail != null && googleEmail.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.mail_outline, size: 14, color: AppColors.textSecondary),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          googleEmail,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama lengkap',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) {
                    final name = (value ?? '').trim();
                    if (name.isEmpty) return 'Nama wajib diisi';
                    if (name.length < 3) return 'Nama minimal 3 karakter';
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.lg),

                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+]'))],
                  decoration: const InputDecoration(
                    labelText: 'Nomor telepon',
                    hintText: '08123456789',
                    prefixIcon: Icon(Icons.phone_android),
                  ),
                  validator: (value) {
                    final phone = (value ?? '').trim();
                    if (phone.isEmpty) return 'Nomor telepon wajib diisi';
                    final valid = RegExp(r'^(\+62|62|0)8[1-9][0-9]{6,11}$').hasMatch(phone);
                    return valid ? null : 'Format nomor tidak valid';
                  },
                ),

                const SizedBox(height: AppSpacing.lg),

                const Text('Jenis kendaraan', style: AppTypography.sectionTitle),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Motor'),
                      avatar: const Icon(Icons.two_wheeler, size: 18),
                      selected: _vehicleType == 'motor',
                      onSelected: (_) => setState(() => _vehicleType = 'motor'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    ChoiceChip(
                      label: const Text('Mobil'),
                      avatar: const Icon(Icons.directions_car, size: 18),
                      selected: _vehicleType == 'car',
                      onSelected: (_) => setState(() => _vehicleType = 'car'),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.lg),

                // Kolom terakhir di mode Google: langsung mengirim, bukan pindah ke sandi.
                TextFormField(
                  controller: _plateController,
                  textInputAction: google == null ? TextInputAction.next : TextInputAction.done,
                  onFieldSubmitted: google == null ? null : (_) => _submit(),
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
                    TextInputFormatter.withFunction(
                      (oldValue, newValue) =>
                          newValue.copyWith(text: newValue.text.toUpperCase()),
                    ),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Nomor polisi',
                    hintText: 'D 1234 ABC',
                    prefixIcon: Icon(
                      _vehicleType == 'car' ? Icons.directions_car : Icons.two_wheeler,
                    ),
                  ),
                  validator: (value) {
                    final plate = (value ?? '').replaceAll(RegExp(r'\s+'), '');
                    if (plate.isEmpty) return 'Nomor polisi wajib diisi';
                    final valid = RegExp(r'^[A-Z]{1,2}[0-9]{1,4}[A-Z]{1,3}$').hasMatch(plate);
                    return valid ? null : 'Contoh yang benar: D 1234 ABC';
                  },
                ),

                // Sandi hanya untuk pendaftaran biasa. Masuk lewat Google tidak memilikinya,
                // jadi kolomnya tidak ditampilkan — dan karena itu pula validatornya tidak
                // ikut berjalan (widget-nya tidak pernah dibangun).
                if (google == null) ...[
                  const SizedBox(height: AppSpacing.lg),

                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.next,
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

                  const SizedBox(height: AppSpacing.lg),

                  TextFormField(
                    controller: _confirmController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Ulangi kata sandi',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: (value) {
                      if ((value ?? '').isEmpty) return 'Ulangi kata sandi';
                      if (value != _passwordController.text) return 'Kata sandi tidak sama';
                      return null;
                    },
                  ),
                ],

                if (_errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _ErrorPanel(message: _errorMessage!),
                ],

                const SizedBox(height: AppSpacing.xl),

                AppButton(
                  label: _retryAfterSeconds > 0
                      ? 'Tunggu ${_retryAfterSeconds}s'
                      : google == null
                      ? 'Daftar'
                      : 'Selesaikan pendaftaran',
                  loading: _submitting,
                  onPressed: _submitting || _retryAfterSeconds > 0 ? null : _submit,
                ),

                const SizedBox(height: AppSpacing.lg),

                const Text(
                  'Dengan mendaftar kamu menyetujui data kendaraan dan dokumenmu '
                  'diperiksa admin Connect.',
                  style: AppTypography.supporting,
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
  const _ErrorPanel({required this.message});

  final String message;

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
            child: Text(
              message,
              style: const TextStyle(fontSize: 13, color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }
}
