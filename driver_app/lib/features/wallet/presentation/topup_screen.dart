import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/driver_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../data/wallet_data.dart';

/// Nominal cepat yang ditawarkan. Yang di luar batas server disaring saat ditampilkan, jadi
/// daftar ini boleh tetap ada walau batasnya berubah.
const _amountPresets = <int>[20_000, 50_000, 100_000, 200_000, 500_000];

/// Top up saldo driver.
///
/// Alurnya tiga langkah dan **tidak ada polling** di dalamnya (§5.3):
///
/// 1. pengguna memilih nominal (reaksi atas tindakan);
/// 2. aplikasi membuka halaman pembayaran milik penyedia **di peramban**, supaya data
///    instrumen pembayaran tidak pernah lewat aplikasi ini;
/// 3. setelah pengguna kembali, statusnya diperiksa **sekali** — otomatis saat aplikasi
///    kembali ke depan, atau saat tombol "Saya sudah bayar" ditekan.
///
/// Saldo tidak bertambah di layar ini. Yang terjadi di sini hanya tagihan; saldo bertambah
/// ketika server menerima notifikasi pembayaran dari penyedia.
class TopUpScreen extends ConsumerStatefulWidget {
  const TopUpScreen({super.key});

  @override
  ConsumerState<TopUpScreen> createState() => _TopUpScreenState();
}

class _TopUpScreenState extends ConsumerState<TopUpScreen>
    with WidgetsBindingObserver {
  final _custom = TextEditingController();
  int? _preset;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _custom.dispose();
    super.dispose();
  }

  /// Pengguna kembali dari peramban: periksa sekali, bukan berkala.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(topUpProvider.notifier).check());
    }
  }

  int? get _amount {
    final preset = _preset;
    if (preset != null) return preset;

    final digits = _custom.text.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? null : int.tryParse(digits);
  }

  Future<void> _submit(DriverWallet wallet) async {
    final amount = _amount;

    if (amount == null) {
      setState(() => _inputError = 'Isi nominal top up dulu.');
      return;
    }
    if (amount < wallet.minTopUpAmount || amount > wallet.maxTopUpAmount) {
      setState(
        () => _inputError =
            'Nominal harus antara ${formatRupiah(wallet.minTopUpAmount)} dan '
            '${formatRupiah(wallet.maxTopUpAmount)}.',
      );
      return;
    }

    setState(() => _inputError = null);

    final ready = await ref.read(topUpProvider.notifier).submit(amount);
    if (!mounted || !ready) return;

    // Halaman pembayaran dibuka segera setelah tagihannya ada: kalau pengguna harus menekan
    // tombol kedua, tagihan yang sudah dibuat hanya menunggu tanpa alasan.
    await _openPaymentPage();
  }

  Future<void> _openPaymentPage() async {
    final url = ref.read(topUpProvider).intent?.paymentUrl;
    if (url == null) return;

    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      _showNotice('Alamat halaman pembayaran tidak valid.');
      return;
    }

    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) _showNotice('Tidak bisa membuka halaman pembayaran.');
    } catch (_) {
      // Peramban tidak tersedia / intent ditolak perangkat.
      _showNotice('Tidak bisa membuka halaman pembayaran.');
    }
  }

  void _showNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(walletProvider);
    final state = ref.watch(topUpProvider);

    ref.listen(topUpProvider, (previous, next) {
      // Saldo berubah di server -> saldo yang ditampilkan di aplikasi harus ikut.
      if (next.isPaid && previous?.isPaid != true) {
        ref.invalidate(walletProvider);
      }

      final notice = next.notice;
      if (notice != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(notice)));
        ref.read(topUpProvider.notifier).dismissNotice();
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Top up saldo')),
      body: SafeArea(child: _body(wallet, state)),
    );
  }

  Widget _body(WalletState wallet, TopUpState state) {
    if (wallet.wallet == null) {
      if (wallet.loading) {
        return const Center(child: CircularProgressIndicator());
      }

      return ErrorState(
        message: wallet.errorMessage ?? 'Saldo tidak bisa dimuat.',
        onRetry: () => ref.read(walletProvider.notifier).refresh(),
      );
    }

    final data = wallet.wallet!;

    if (!data.topUpAvailable) {
      return const EmptyState(
        icon: Icons.credit_card_off_outlined,
        title: 'Top up belum aktif',
        message: 'Hubungi admin untuk mengisi saldo dompetmu.',
      );
    }

    if (state.isPaid) return _successView(data, state);
    if (state.intent != null) return _paymentView(data, state);

    return _formView(data, state);
  }

  /// Langkah 1: pilih nominal.
  Widget _formView(DriverWallet wallet, TopUpState state) {
    final presets = _amountPresets
        .where(
          (value) =>
              value >= wallet.minTopUpAmount && value <= wallet.maxTopUpAmount,
        )
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        AppCard(
          child: Row(
            children: [
              const Expanded(
                child: Text('Saldo saat ini', style: AppTypography.supporting),
              ),
              Text(
                formatRupiah(wallet.balance),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        const Text('Pilih nominal', style: AppTypography.sectionTitle),
        const SizedBox(height: AppSpacing.md),

        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final amount in presets)
              ChoiceChip(
                label: Text(formatRupiah(amount)),
                selected: _preset == amount,
                onSelected: (_) => setState(() {
                  _preset = amount;
                  _custom.clear();
                  _inputError = null;
                }),
              ),
          ],
        ),

        const SizedBox(height: AppSpacing.lg),

        AppTextField(
          controller: _custom,
          labelText: 'Nominal lain',
          hintText: '150000',
          prefixIcon: Icons.payments_outlined,
          keyboardType: TextInputType.number,
          errorText: _inputError,
          onChanged: (value) => setState(() {
            // Mengetik nominal sendiri membatalkan pilihan cepatnya, supaya tidak ada dua
            // sumber nominal yang bisa berbeda.
            _preset = null;
            _inputError = null;
          }),
        ),

        if (_amount != null && _inputError == null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Kamu akan membayar ${formatRupiah(_amount!)}.',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],

        const SizedBox(height: AppSpacing.xs),
        Text(
          'Batas ${formatRupiah(wallet.minTopUpAmount)} – ${formatRupiah(wallet.maxTopUpAmount)} '
          'per transaksi.',
          style: AppTypography.supporting,
        ),

        if (state.errorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          _InlineError(message: state.errorMessage!),
        ],

        const SizedBox(height: AppSpacing.xl),

        AppButton(
          label: 'Lanjut bayar',
          icon: Icons.open_in_new,
          loading: state.submitting,
          onPressed: state.submitting ? null : () => _submit(wallet),
        ),
      ],
    );
  }

  /// Langkah 2: tagihan sudah ada, pembayarannya belum tentu.
  Widget _paymentView(DriverWallet wallet, TopUpState state) {
    final intent = state.intent!;
    final closed = !intent.status.isPending;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Menunggu pembayaran',
                      style: AppTypography.sectionTitle,
                    ),
                  ),
                  _StatusBadge(status: intent.status),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                formatRupiah(intent.amount),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              if (intent.expiresAt != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Berlaku sampai ${formatClock(intent.expiresAt)}.',
                  style: AppTypography.supporting,
                ),
              ],
            ],
          ),
        ),

        if (state.errorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          _InlineError(message: state.errorMessage!),
        ],

        const SizedBox(height: AppSpacing.xl),

        if (intent.hasPaymentPage) ...[
          AppButton(
            label: 'Buka halaman pembayaran',
            icon: Icons.open_in_new,
            onPressed: _openPaymentPage,
          ),
          const SizedBox(height: AppSpacing.md),
        ],

        if (intent.status.isPending)
          AppButton(
            label: 'Saya sudah bayar',
            variant: AppButtonVariant.outlined,
            icon: Icons.refresh,
            loading: state.checking,
            onPressed: state.checking
                ? null
                : () => ref.read(topUpProvider.notifier).check(),
          )
        else ...[
          Text(
            closed && intent.status.wire == 'expired'
                ? 'Tagihan sudah kedaluwarsa. Buat tagihan baru.'
                : 'Pembayaran tidak berhasil. Buat tagihan baru.',
            style: AppTypography.supporting,
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Top up ulang',
            variant: AppButtonVariant.outlined,
            onPressed: () => ref.read(topUpProvider.notifier).reset(),
          ),
        ],

        const SizedBox(height: AppSpacing.md),
        Text(
          'Saldo saat ini ${formatRupiah(wallet.balance)}.',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  /// Langkah 3: pembayaran dikonfirmasi penyedia.
  Widget _successView(DriverWallet wallet, TopUpState state) {
    final amount = state.intent?.amount ?? 0;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const SizedBox(height: AppSpacing.xl),
        const Icon(Icons.check_circle, size: 72, color: AppColors.primary),
        const SizedBox(height: AppSpacing.lg),
        const Center(
          child: Text('Top up berhasil', style: AppTypography.screenTitle),
        ),
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: Text(
            '${formatRupiah(amount)} sudah masuk ke saldo dompetmu.',
            textAlign: TextAlign.center,
            style: AppTypography.supporting,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          child: Row(
            children: [
              const Expanded(
                child: Text('Saldo sekarang', style: AppTypography.supporting),
              ),
              Text(
                formatRupiah(wallet.balance),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        AppButton(label: 'Kembali ke dompet', onPressed: () => context.pop()),
        const SizedBox(height: AppSpacing.md),
        AppButton(
          label: 'Top up lagi',
          variant: AppButtonVariant.outlined,
          onPressed: () => ref.read(topUpProvider.notifier).reset(),
        ),
      ],
    );
  }
}

/// Status tagihan sebagai label berwarna — dibaca dengan sekali lihat, bukan dari kalimat.
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final DriverTopUpStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status.wire) {
      'paid' => (AppColors.primaryLight, AppColors.primaryDark),
      'failed' => (AppColors.error.withValues(alpha: 0.08), AppColors.error),
      'expired' => (AppColors.background, AppColors.textSecondary),
      _ => (AppColors.background, AppColors.warning),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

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
          const Icon(Icons.error_outline, size: 16, color: AppColors.error),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }
}
