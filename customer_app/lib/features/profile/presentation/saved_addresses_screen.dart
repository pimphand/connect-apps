import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../booking/presentation/location_picker_sheet.dart';
import '../data/saved_address.dart';
import '../data/saved_addresses_data.dart';
import 'saved_address_ui.dart';

/// Alamat favorit yang disimpan **di perangkat** (belum ada endpoint alamat di server).
///
/// Lokasinya dipilih lewat pemilih yang sama dengan alur pemesanan, jadi titik yang tersimpan
/// adalah titik yang benar-benar bisa dipakai memesan — bukan alamat yang diketik ulang.
class SavedAddressesScreen extends ConsumerWidget {
  const SavedAddressesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addresses = ref.watch(savedAddressesProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Alamat tersimpan')),
      body: SafeArea(
        child: addresses.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorState(
            message: 'Gagal membaca alamat tersimpan',
            onRetry: () => ref.invalidate(savedAddressesProvider),
          ),
          data: (list) => list.isEmpty
              ? _EmptyAddresses(onAdd: () => _add(context, ref))
              : ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    for (final address in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: _AddressCard(
                          address: address,
                          onEdit: () => _edit(context, ref, address),
                          onDelete: () => _confirmDelete(context, ref, address),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                    AppButton(
                      label: 'Tambah alamat',
                      icon: AppIcons.add,
                      variant: AppButtonVariant.outlined,
                      onPressed: () => _add(context, ref),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final location = await LocationPickerSheet.show(context, title: 'Pilih lokasi alamat');
    if (location == null || !context.mounted) return;

    final draft = await showDialog<_AddressDraft>(
      context: context,
      builder: (_) => _AddressLabelDialog(address: location.address),
    );
    if (draft == null) return;

    await ref.read(savedAddressesProvider.notifier).add(
      SavedAddress(
        // Penanda unik dari jam perangkat cukup: hanya ada satu penulis (aplikasi ini).
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        label: draft.label,
        address: location.address,
        latitude: location.latitude,
        longitude: location.longitude,
        kind: draft.kind,
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, SavedAddress address) async {
    final draft = await showDialog<_AddressDraft>(
      context: context,
      builder: (_) => _AddressLabelDialog(
        address: address.address,
        initialLabel: address.label,
        initialKind: address.kind,
      ),
    );
    if (draft == null) return;

    // Titik lokasinya tidak diubah di sini: mengganti alamat berarti memilih ulang titik, dan
    // itu lebih jelas lewat "Tambah alamat" daripada form yang diam-diam memindahkan pin.
    await ref.read(savedAddressesProvider.notifier).replace(
      SavedAddress(
        id: address.id,
        label: draft.label,
        address: address.address,
        latitude: address.latitude,
        longitude: address.longitude,
        kind: draft.kind,
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, SavedAddress address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus alamat?'),
        content: Text('"${address.label}" akan dihapus dari perangkat ini.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(savedAddressesProvider.notifier).remove(address.id);
  }
}

class _EmptyAddresses extends StatelessWidget {
  const _EmptyAddresses({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const SizedBox(height: AppSpacing.xxl),
        const EmptyState(
          icon: AppIcons.bookmark,
          title: 'Belum ada alamat',
          message: 'Simpan rumah atau kantor supaya memesan jadi lebih cepat.',
        ),
        const SizedBox(height: AppSpacing.lg),
        AppButton(label: 'Tambah alamat', icon: AppIcons.add, onPressed: onAdd),
      ],
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.address,
    required this.onEdit,
    required this.onDelete,
  });

  final SavedAddress address;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(iconForAddressKind(address.kind), color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  address.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  address.address,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onEdit,
            tooltip: 'Ubah',
            icon: const Icon(AppIcons.edit, size: 20, color: AppColors.textSecondary),
          ),
          IconButton(
            onPressed: onDelete,
            tooltip: 'Hapus',
            icon: const Icon(AppIcons.delete, size: 20, color: AppColors.error),
          ),
        ],
      ),
    );
  }
}

/// Hasil dialog nama alamat.
typedef _AddressDraft = ({String label, SavedAddressKind kind});

/// Dialog kecil untuk menamai alamat dan memilih jenisnya.
///
/// Nama awal mengikuti jenis supaya menyimpan "Rumah" cukup satu ketukan, tetapi tetap bisa
/// ditimpa (mis. "Rumah Ibu").
class _AddressLabelDialog extends StatefulWidget {
  const _AddressLabelDialog({
    required this.address,
    this.initialLabel,
    this.initialKind = SavedAddressKind.home,
  });

  final String address;
  final String? initialLabel;
  final SavedAddressKind initialKind;

  @override
  State<_AddressLabelDialog> createState() => _AddressLabelDialogState();
}

class _AddressLabelDialogState extends State<_AddressLabelDialog> {
  late final TextEditingController _label = TextEditingController(
    text: widget.initialLabel ?? labelForAddressKind(widget.initialKind),
  );
  late SavedAddressKind _kind = widget.initialKind;
  bool _touched = false;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _label.text.trim();
    final showError = _touched && label.isEmpty;

    return AlertDialog(
      title: const Text('Simpan alamat'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.address,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _label,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Nama alamat',
              errorText: showError ? 'Nama tidak boleh kosong.' : null,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final kind in SavedAddressKind.values)
                ChoiceChip(
                  label: Text(labelForAddressKind(kind)),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            _touched = true;
            if (label.isEmpty) {
              setState(() {});
              return;
            }
            Navigator.of(context).pop((label: label, kind: _kind));
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
