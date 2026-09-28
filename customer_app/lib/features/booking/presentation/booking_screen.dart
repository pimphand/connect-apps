import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/maps/map_types.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/booking_data.dart';

class BookingScreen extends ConsumerStatefulWidget {
  const BookingScreen({super.key, required this.serviceId});

  final String serviceId;

  @override
  ConsumerState<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends ConsumerState<BookingScreen> {
  @override
  void initState() {
    super.initState();
    // Set mock pickup & destination for demo
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final notifier = ref.read(bookingProvider.notifier);
      notifier.setPickup(const LocationResult(
        latitude: -6.2088,
        longitude: 106.8456,
        address: 'RS Agung',
      ));
      notifier.setDestination(const LocationResult(
        latitude: -6.2146,
        longitude: 106.8110,
        address: 'Kantor',
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final bookingState = ref.watch(bookingProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Map placeholder
          Positioned.fill(
            child: Container(
              color: const Color(0xFFE8F5E9),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.map,
                      size: 64,
                      color: AppColors.primary,
                    ),
                    SizedBox(height: AppSpacing.md),
                    Text(
                      'Google Maps',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Integrasi Google Maps SDK',
                      style: AppTypography.supporting,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Back button
          Positioned(
            top: MediaQuery.of(context).padding.top + AppSpacing.md,
            left: AppSpacing.lg,
            child: MapFloatingButton(
              icon: Icons.arrow_back,
              onPressed: () => context.pop(),
            ),
          ),

          // Pickup & Destination floating card
          Positioned(
            top: MediaQuery.of(context).padding.top + AppSpacing.md,
            right: AppSpacing.lg,
            left: 70,
            child: _LocationCard(
              pickup: bookingState.pickup,
              destination: bookingState.destination,
              onPickupTap: () {
                // TODO: Open location picker
              },
              onDestinationTap: () {
                // TODO: Open location picker
              },
            ),
          ),

          // Bottom sheet content
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BookingBottomSheet(
              bookingState: bookingState,
            ),
          ),
        ],
      ),
    );
  }
}

// Floating location card
class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.pickup,
    required this.destination,
    required this.onPickupTap,
    required this.onDestinationTap,
  });

  final LocationResult? pickup;
  final LocationResult? destination;
  final VoidCallback onPickupTap;
  final VoidCallback onDestinationTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          // Pickup
          _LocationField(
            label: 'TITIK JEMPUT',
            address: pickup?.address ?? 'Memuat lokasi...',
            dotColor: AppColors.textSecondary,
            onTap: onPickupTap,
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Divider(height: 1, color: AppColors.border),
          ),

          // Destination
          _LocationField(
            label: 'TUJUAN',
            address: destination?.address ?? 'Pilih tujuan',
            dotColor: AppColors.primary,
            onTap: onDestinationTap,
          ),
        ],
      ),
    );
  }
}

class _LocationField extends StatelessWidget {
  const _LocationField({
    required this.label,
    required this.address,
    required this.dotColor,
    required this.onTap,
  });

  final String label;
  final String address;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          // Dot indicator
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  address,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Icon(
            Icons.edit,
            color: AppColors.textSecondary,
            size: 18,
          ),
        ],
      ),
    );
  }
}

// Bottom sheet with vehicle selection, payment, voucher, and CTA
class _BookingBottomSheet extends ConsumerWidget {
  const _BookingBottomSheet({required this.bookingState});

  final BookingState bookingState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Vehicle selection
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: _VehicleSelection(
              selectedServiceId: bookingState.selectedServiceId,
              fareEstimate: bookingState.fareEstimate,
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Voucher row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: GestureDetector(
              onTap: () {
                // TODO: Open voucher selection
              },
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: const Row(
                  children: [
                    Text('🎟', style: TextStyle(fontSize: 18)),
                    SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        'Pakai voucher',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Payment method
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: _PaymentMethodSelector(
              selectedMethodId: bookingState.selectedPaymentMethodId,
              onMethodSelected: (methodId) {
                ref
                    .read(bookingProvider.notifier)
                    .selectPaymentMethod(methodId);
              },
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Order CTA
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              MediaQuery.of(context).padding.bottom + AppSpacing.lg,
            ),
            child: Column(
              children: [
                // Price summary
                if (bookingState.fareEstimate != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total tarif',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          'Rp ${_formatPrice(bookingState.totalFare)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),

                // CTA button
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: AppButton(
                    label: bookingState.status == BookingStatus.creatingOrder
                        ? 'Memproses pesanan...'
                        : 'Pesan Sekarang',
                    onPressed: bookingState.canOrder
                        ? () async {
                            final order = await ref
                                .read(bookingProvider.notifier)
                                .createOrder();
                            if (order != null && context.mounted) {
                              context.push(AppRoutes.orderSearching(order.id));
                            }
                          }
                        : null,
                    loading:
                        bookingState.status == BookingStatus.creatingOrder,
                  ),
                ),

                const SizedBox(height: AppSpacing.xs),

                // Cancel button
                TextButton(
                  onPressed: () => context.pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    minimumSize: const Size(48, 44),
                  ),
                  child: const Text(
                    'Batal',
                    style: TextStyle(fontSize: 14, color: AppColors.error),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Vehicle selection widget
class _VehicleSelection extends StatelessWidget {
  const _VehicleSelection({
    required this.selectedServiceId,
    this.fareEstimate,
  });

  final String selectedServiceId;
  final FareEstimate? fareEstimate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.two_wheeler,
                color: AppColors.primary,
                size: 24,
              ),
              const SizedBox(width: AppSpacing.md),
              const Expanded(
                child: Text(
                  'Connect Motor',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              if (fareEstimate != null)
                Text(
                  'Rp ${_formatPrice(fareEstimate!.totalFare)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
          if (fareEstimate != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Untuk 1 penumpang · ${_formatDistance(fareEstimate!.distanceMeters)} · ${_formatDuration(fareEstimate!.durationSeconds)}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// Payment method selector
class _PaymentMethodSelector extends StatelessWidget {
  const _PaymentMethodSelector({
    required this.selectedMethodId,
    required this.onMethodSelected,
  });

  final String selectedMethodId;
  final ValueChanged<String> onMethodSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _PaymentChip(
            label: 'Tunai',
            icon: Icons.money,
            isSelected: selectedMethodId == 'cash',
            onTap: () => onMethodSelected('cash'),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _PaymentChip(
            label: 'Saldo',
            icon: Icons.account_balance_wallet,
            isSelected: selectedMethodId == 'connectpay',
            onTap: () => onMethodSelected('connectpay'),
          ),
        ),
      ],
    );
  }
}

class _PaymentChip extends StatelessWidget {
  const _PaymentChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryLight : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? AppColors.primary : AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatPrice(int price) {
  return price.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
}

String _formatDistance(int meters) {
  if (meters < 1000) return '$meters m';
  final km = meters / 1000;
  return '${km.toStringAsFixed(1)} km';
}

String _formatDuration(int seconds) {
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes menit';
  final hours = minutes ~/ 60;
  final remainingMinutes = minutes % 60;
  return '$hours jam $remainingMinutes menit';
}
