import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/models/driver_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../data/wallet_data.dart';

/// Dompet driver: saldo, jalan menuju top up, dan mutasinya.
///
/// Kenapa saldo driver perlu ditampilkan sama sekali: order **tunai** menagih biaya layanan ke
/// saldo ini saat perjalanan diselesaikan. Tanpa layar ini, driver yang saldonya kurang hanya
/// melihat penolakan (`DRIVER_BALANCE_INSUFFICIENT`) tanpa tahu angkanya — atau cara mengisinya.
///
/// Tidak ada perhitungan uang di layar ini: saldo dan `balance_after` datang dari server, dan
/// daftar mutasinya mengikuti halaman yang dikirim `GET /driver/wallet/ledger`.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  /// Halaman mutasi berikutnya dimuat saat pengguna mendekati ujung daftar — bukan timer,
  /// dan bukan setiap frame (§5.3).
  void _onScroll() {
    if (!_scroll.hasClients) return;

    final remaining = _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining > 320) return;

    ref.read(walletProvider.notifier).loadOlder();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Dompet'),
        actions: [
          IconButton(
            tooltip: 'Riwayat top up',
            onPressed: () => context.push(AppRoutes.walletTopUpHistory),
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: state.loading
                ? null
                : () => ref.read(walletProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _body(state),
    );
  }

  Widget _body(WalletState state) {
    if (state.loading && state.wallet == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.wallet == null) {
      return ErrorState(
        message: state.errorMessage ?? 'Saldo tidak bisa dimuat.',
        onRetry: () => ref.read(walletProvider.notifier).refresh(),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(walletProvider.notifier).refresh(),
      child: ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _BalanceCard(balance: state.balance, loading: state.loading),
          const SizedBox(height: AppSpacing.md),
          _TopUpAction(
            canTopUp: state.canTopUp,
            onTap: () => context.push(AppRoutes.walletTopUp),
          ),
          const SizedBox(height: AppSpacing.xl),

          Row(
            children: [
              const Expanded(
                child: Text('Mutasi saldo', style: AppTypography.sectionTitle),
              ),
              if (state.loadingOlder)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          if (state.errorMessage != null && state.entries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                state.errorMessage!,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ),

          if (state.entries.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Belum ada mutasi',
              message: 'Mutasi saldo akan tercatat di sini.',
            )
          else ...[
            for (final entry in state.entries) _LedgerRow(entry: entry),
            if (state.hasMore)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: TextButton(
                  onPressed: state.loadingOlder
                      ? null
                      : () => ref.read(walletProvider.notifier).loadOlder(),
                  child: const Text('Muat mutasi lama'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Saldo terkini. Angkanya besar dan sendirian karena inilah satu-satunya alasan layar ini
/// dibuka.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance, required this.loading});

  final int balance;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_outlined, size: 16, color: Colors.white70),
              const SizedBox(width: AppSpacing.xs),
              const Text(
                'Saldo dompet',
                style: TextStyle(fontSize: 12, color: Colors.white70),
              ),
              const Spacer(),
              if (loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            formatRupiah(balance),
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Dipakai untuk biaya layanan order tunai. Penghasilan ConnectPay masuk ke saldo ini.',
            style: TextStyle(fontSize: 11, height: 1.4, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

/// Jalan menuju top up — satu tombol, karena tidak ada yang lain yang perlu dipilih di sini.
class _TopUpAction extends StatelessWidget {
  const _TopUpAction({required this.canTopUp, required this.onTap});

  final bool canTopUp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppButton(
          label: 'Top up saldo',
          icon: Icons.add_card,
          onPressed: canTopUp ? onTap : null,
        ),
        if (!canTopUp) ...[
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Top up belum aktif. Hubungi admin.',
            style: AppTypography.supporting,
          ),
        ],
      ],
    );
  }
}

/// Satu baris mutasi: alasan, waktu, dan saldo setelahnya.
///
/// Baris yang menyebut sebuah order (`ref_order_id` terisi — penghasilan perjalanan atau biaya
/// layanan order tunai) bisa disentuh untuk membuka detail perjalanannya. Pertanyaan yang muncul
/// setelah membaca mutasi hampir selalu \"perjalanan yang mana?\", dan id order mentah tidak
/// berarti apa-apa bagi driver. Baris tanpa order (top up, penyesuaian admin) tidak diberi tanda
/// panah karena memang tidak ada yang bisa dibuka.
class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry});

  final DriverLedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final positive = entry.delta >= 0;
    final color = positive ? AppColors.primaryDark : AppColors.textPrimary;
    final orderId = entry.refOrderId;

    return AppCard(
      onTap: orderId == null ? null : () => context.push(AppRoutes.historyDetail(orderId)),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: positive ? AppColors.primaryLight : AppColors.background,
              shape: BoxShape.circle,
            ),
            child: Icon(
              positive ? Icons.arrow_downward : Icons.arrow_upward,
              size: 16,
              color: positive ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driverLedgerReasonLabel(entry.reason),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  // `balance_after` ditampilkan karena pertanyaan berikutnya selalu
                  // "kalau begitu saldonya jadi berapa?".
                  '${formatDateTime(entry.createdAt)} · saldo ${formatRupiah(entry.balanceAfter)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            positive
                ? '+${formatRupiah(entry.delta)}'
                : '-${formatRupiah(entry.delta.abs())}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          if (orderId != null) ...[
            const SizedBox(width: AppSpacing.xs),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.textSecondary),
          ],
        ],
      ),
    );
  }
}
