import 'dart:async';
import '../../../core/theme/app_icons.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/location/location_service.dart';
import '../../../core/maps/map_service.dart';
import '../../../core/maps/map_types.dart';
import '../../../core/theme/app_theme.dart';

/// Pemilih lokasi: pencarian alamat (Nominatim) atau lokasi perangkat saat ini.
///
/// Mengembalikan [LocationResult] lewat `Navigator.pop`, atau `null` bila dibatalkan.
/// Titik dari ketukan peta ditangani langsung di layar booking.
class LocationPickerSheet extends ConsumerStatefulWidget {
  const LocationPickerSheet({super.key, required this.title});

  final String title;

  static Future<LocationResult?> show(BuildContext context, {required String title}) {
    return showModalBottomSheet<LocationResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => LocationPickerSheet(title: title),
    );
  }

  @override
  ConsumerState<LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends ConsumerState<LocationPickerSheet> {
  final _controller = TextEditingController();

  Timer? _debounce;
  List<LocationResult> _results = const [];
  bool _searching = false;
  bool _locating = false;
  String? _message;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();

    // Debounce 450 ms: kebijakan Nominatim membatasi 1 permintaan/detik.
    _debounce = Timer(const Duration(milliseconds: 450), () => _search(query));
  }

  Future<void> _search(String query) async {
    if (query.trim().length < 3) {
      setState(() {
        _results = const [];
        _message = null;
      });
      return;
    }

    setState(() {
      _searching = true;
      _message = null;
    });

    final results = await ref.read(mapServiceProvider).search(query);

    if (!mounted) return;
    setState(() {
      _searching = false;
      _results = results;
      _message = results.isEmpty ? 'Lokasi tidak ditemukan' : null;
    });
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _locating = true;
      _message = null;
    });

    try {
      final point = await ref.read(locationServiceProvider).getCurrentLocation();
      final resolved = await ref
          .read(mapServiceProvider)
          .reverseGeocode(latitude: point.latitude, longitude: point.longitude);

      if (mounted) Navigator.of(context).pop(resolved);
    } on LocationServiceException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'Tidak bisa mengambil lokasi saat ini');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.78),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.md),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              0,
            ),
            child: Text(widget.title, style: AppTypography.sectionTitle),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onQueryChanged,
              onSubmitted: _search,
              decoration: InputDecoration(
                hintText: 'Cari jalan, gedung, atau tempat',
                prefixIcon: const Icon(AppIcons.search),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
            ),
          ),

          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                _message!,
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: InkWell(
              onTap: _locating ? null : _useCurrentLocation,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    if (_locating)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(AppIcons.myLocation, size: 18, color: AppColors.primaryDark),
                    const SizedBox(width: AppSpacing.md),
                    const Text(
                      'Gunakan lokasi saat ini',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          Flexible(
            // `Material` transparan: tanpa ini Flutter memperingatkan bahwa latar
            // & efek ketukan ListTile tidak terlihat karena tertutup DecoratedBox
            // milik sheet.
            child: Material(
              type: MaterialType.transparency,
              child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
                itemCount: _results.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final result = _results[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      AppIcons.locationLabel,
                      color: AppColors.textSecondary,
                    ),
                    title: Text(
                      result.address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                    ),
                    onTap: () => Navigator.of(context).pop(result),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
