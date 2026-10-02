import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../settings/data/settings_data.dart';
import '../data/history_data.dart';

/// Detail satu perjalanan + timeline-nya (§10.5).
///
/// Timelinenya datang bersama order yang sama (`timeline` di `OrderDetailDTO`), jadi tidak
/// ada permintaan kedua — dan tidak ada pula penyusunan cerita di klien: yang tampil adalah
/// urutan `to_status` beserta `actor_name`/`note` apa adanya dari server.
class HistoryDetailScreen extends ConsumerWidget {
  const HistoryDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(historyDetailProvider(orderId));
    final distanceUnit = ref.watch(settingsProvider).distanceUnit;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Detail perjalanan')),
      body: order.when(
        loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
        error: (error, _) => ErrorState(
          message: 'Perjalanan tidak bisa dimuat',
          onRetry: () => ref.invalidate(historyDetailProvider(orderId)),
        ),
        data: (order) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(historyDetailProvider(orderId)),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              _HeaderCard(order: order),
              const SizedBox(height: AppSpacing.md),
              _RouteCard(order: order, distanceUnit: distanceUnit),
              const SizedBox(height: AppSpacing.md),
              _PaymentCard(order: order),
              const SizedBox(height: AppSpacing.md),
              _TimelineCard(events: order.timeline),
              const SizedBox(height: AppSpacing.xxl),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.order});

  final ApiOrder order;

  @override
  Widget build(BuildContext context) {
    final cancel = order.cancel;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.code,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              OrderStatusBadge(status: order.status),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            formatDateTime(order.createdAt),
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            order.customer?.name ?? 'Penumpang',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (cancel != null && cancel.reason != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(
                'Alasan pembatalan: ${cancel.reason}',
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.order, required this.distanceUnit});

  final ApiOrder order;
  final DistanceUnit distanceUnit;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          _AddressRow(
            icon: Icons.my_location,
            label: 'Jemput',
            text: order.pickup.address,
          ),
          const SizedBox(height: AppSpacing.md),
          _AddressRow(icon: Icons.place, label: 'Tujuan', text: order.drop.address),
          const Divider(height: AppSpacing.xl, color: AppColors.border),
          Row(
            children: [
              const Icon(Icons.route, size: 15, color: AppColors.textSecondary),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Jarak perjalanan',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const Spacer(),
              Text(
                order.distanceMeters == 0
                    ? '-'
                    : formatDistanceIn(distanceUnit, order.distanceMeters),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.order});

  final ApiOrder order;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pembayaran', style: AppTypography.sectionTitle),
          const SizedBox(height: AppSpacing.md),
          _SummaryRow(label: 'Tarif', value: formatRupiah(order.fare)),
          if (order.discount > 0)
            _SummaryRow(label: 'Diskon', value: '- ${formatRupiah(order.discount)}'),
          _SummaryRow(
            label: 'Total',
            value: formatRupiah(order.total),
            emphasize: true,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            switch (order.paymentMethod) {
              'cash' => 'Tunai — dibayar langsung oleh penumpang',
              'midtrans' => 'Midtrans — sudah dibayar lewat halaman Midtrans',
              _ => 'ConnectPay — terdebit dari saldo penumpang',
            },
            style: AppTypography.supporting,
          ),
        ],
      ),
    );
  }
}

class _TimelineCard extends StatelessWidget {
  const _TimelineCard({required this.events});

  final List<ApiOrderEvent> events;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Riwayat status', style: AppTypography.sectionTitle),
          const SizedBox(height: AppSpacing.md),
          if (events.isEmpty)
            const Text(
              'Server tidak mengirim rincian status untuk perjalanan ini.',
              style: AppTypography.supporting,
            )
          else
            for (var i = 0; i < events.length; i++)
              _TimelineTile(
                event: events[i],
                isLast: i == events.length - 1,
              ),
        ],
      ),
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({required this.event, required this.isLast});

  final ApiOrderEvent event;
  final bool isLast;

  /// Siapa yang memicu transisi; kode peran dari server, bukan nama tabel.
  String? get _actor {
    final name = event.actorName;
    if (name != null && name.isNotEmpty) return name;

    return switch (event.actorType) {
      'driver' => 'Driver',
      'customer' => 'Penumpang',
      'admin' => 'Admin',
      'system' => 'Sistem',
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              if (!isLast)
                const Expanded(
                  child: VerticalDivider(width: 10, thickness: 1, color: AppColors.border),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    orderStatusLabel(event.toStatus),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    [formatDateTime(event.createdAt), ?_actor].join(' · '),
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                  if (event.note != null && event.note!.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      event.note!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.icon, required this.label, required this.text});

  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              Text(
                text.isEmpty ? 'Alamat tidak tersedia' : text,
                style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.emphasize = false});

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: emphasize ? 14 : 12,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
