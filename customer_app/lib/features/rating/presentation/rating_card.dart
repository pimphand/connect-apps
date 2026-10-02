import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/repositories/booking_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import 'rating_stars.dart';

/// Kartu penilaian perjalanan yang tampil setelah order `completed`.
///
/// Dua keadaan:
/// - **belum dinilai** → bintang interaktif (1–5) + komentar opsional + tombol kirim;
/// - **sudah dinilai** → bintang baca-saja + ucapan terima kasih (tidak bisa diubah).
///
/// Aturan server tetap sumber kebenarannya: bila order ternyata baru saja dinilai dari
/// perangkat/layar lain, jawaban `ORDER_ALREADY_RATED` diperlakukan sebagai keadaan "sudah
/// dinilai", bukan galat.
class RatingCard extends ConsumerStatefulWidget {
  const RatingCard({super.key, required this.orderId, this.initialRating});

  final String orderId;
  final ApiOrderRating? initialRating;

  @override
  ConsumerState<RatingCard> createState() => _RatingCardState();
}

class _RatingCardState extends ConsumerState<RatingCard> {
  final _comment = TextEditingController();

  var _stars = 0;
  var _busy = false;
  String? _error;
  ApiOrderRating? _submitted;

  @override
  void initState() {
    super.initState();
    _submitted = widget.initialRating;
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_stars < 1 || _busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final comment = _comment.text.trim();
      final rating = await ref.read(bookingRepositoryProvider).rateOrder(
        orderId: widget.orderId,
        stars: _stars,
        comment: comment.isEmpty ? null : comment,
      );

      if (!mounted) return;
      setState(() {
        _submitted = rating;
        _busy = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;

      final existing = error.code == 'ORDER_ALREADY_RATED'
          ? _ratingFromDetails(error.details)
          : null;

      setState(() {
        _busy = false;
        if (existing != null) {
          _submitted = existing;
        } else {
          _error = error.message;
        }
      });
    }
  }

  ApiOrderRating? _ratingFromDetails(Map<String, dynamic> details) {
    final raw = details['rating'];
    if (raw is! Map) return null;

    try {
      return ApiOrderRating.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final submitted = _submitted;
    if (submitted != null) return _RatedView(rating: submitted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Beri nilai perjalanan',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: RatingStars(
            value: _stars,
            onChanged: _busy ? null : (value) => setState(() => _stars = value),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        AppTextField(
          controller: _comment,
          hintText: 'Komentar (opsional)',
          maxLength: 280,
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            _error!,
            style: const TextStyle(fontSize: 12, color: AppColors.error),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        AppButton(
          label: 'Kirim penilaian',
          loading: _busy,
          onPressed: _stars < 1 ? null : _submit,
        ),
      ],
    );
  }
}

class _RatedView extends StatelessWidget {
  const _RatedView({required this.rating});

  final ApiOrderRating rating;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Penilaianmu',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            RatingStars(value: rating.stars, size: 24),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '${rating.stars} dari 5',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text(
          'Terima kasih, penilaianmu terkirim.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
