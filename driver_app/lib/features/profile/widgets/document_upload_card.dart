import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/media/driver_media.dart';
import '../../../core/models/driver_models.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/repositories/driver_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/data/auth_controller.dart';

/// Jenis dokumen yang wajib, beserta namanya untuk pengguna.
const _documentKinds = <String, String>{'ktp': 'KTP', 'sim': 'SIM', 'stnk': 'STNK'};

/// Kartu unggah dokumen KTP/SIM/STNK.
///
/// Dipakai di dua tempat yang berbeda keadaan: layar \"menunggu verifikasi\" (driver baru,
/// dokumen belum ada) dan tab Profil (dokumen sudah ada, mungkin perlu diganti karena ditolak
/// atau kedaluwarsa).
///
/// Baris yang ditampilkan **hanya yang masih bisa dikerjakan**: ketiga jenis selama belum ada
/// berkasnya (driver baru tetap butuh tombol unggah pertamanya), ditambah yang sudah diunggah
/// tetapi belum terverifikasi atau ditolak. Dokumen yang **sudah terverifikasi tidak tampil**
/// — tidak ada lagi yang bisa driver lakukan padanya, dan menampilkannya hanya mengundang
/// klik \"Ganti\" yang justru membatalkan verifikasinya. Kalau ketiganya sudah terverifikasi,
/// kartunya hilang sama sekali; status akun di atasnya sudah menyatakan hal yang sama.
///
/// Unggahan menggantikan berkas untuk jenis yang sama dan **mereset verifikasinya** (aturan
/// server): yang berubah isinya tidak boleh tetap dianggap sudah diperiksa.
class DocumentUploadCard extends ConsumerStatefulWidget {
  const DocumentUploadCard({super.key, this.description});

  /// Kalimat penjelas di bawah judul; `null` = tidak ditampilkan.
  final String? description;

  @override
  ConsumerState<DocumentUploadCard> createState() => _DocumentUploadCardState();
}

class _DocumentUploadCardState extends ConsumerState<DocumentUploadCard> {
  /// Jenis yang sedang diunggah — dipakai untuk menonaktifkan tombol dan menampilkan spinner
  /// hanya pada baris yang bersangkutan, bukan seluruh kartu.
  String? _busyKind;

  Future<void> _upload(String kind) async {
    if (_busyKind != null) return;

    final source = await _chooseSource();
    if (source == null) return;

    setState(() => _busyKind = kind);

    try {
      final picked = await pickDriverDocument(source);
      if (picked == null) return; // dibatalkan pengguna, bukan kegagalan

      final detail = await ref
          .read(driverRepositoryProvider)
          .uploadDocument(
            kind: kind,
            bytes: picked.bytes,
            filename: picked.filename,
            contentType: picked.mimeType,
          );

      // Balasan server sudah memuat status verifikasi terbaru, jadi tidak perlu `GET /me` lagi.
      ref.read(authControllerProvider.notifier).updateDetail(detail);

      if (mounted) {
        _showMessage('${_documentKinds[kind]} terkirim. Menunggu pemeriksaan admin.');
      }
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message, isError: true);
    } catch (_) {
      if (mounted) _showMessage('Dokumen tidak bisa dikirim. Coba lagi.', isError: true);
    } finally {
      if (mounted) setState(() => _busyKind = null);
    }
  }

  /// Pilihan sumber berkas. Kamera lebih sering dipakai (memotret KTP langsung), jadi ia yang
  /// ditawarkan lebih dulu.
  Future<ImageSource?> _chooseSource() {
    return AppBottomSheet.show<ImageSource>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Ambil dengan kamera'),
            onTap: () => Navigator.of(context).pop(ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Pilih dari galeri'),
            onTap: () => Navigator.of(context).pop(ImageSource.gallery),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.error : AppColors.textPrimary,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(currentDriverProvider)?.documents ?? const <DriverDocument>[];

    final actionable = _documentKinds.entries.where((entry) {
      final document = _documentFor(documents, entry.key);
      return document == null || !document.verified;
    }).toList();

    // Semuanya sudah terverifikasi: tidak ada yang perlu ditampilkan, jadi kartunya (termasuk
    // judul dan jaraknya) ikut hilang — bukan tersisa sebagai kotak kosong.
    if (actionable.isEmpty) return const SizedBox.shrink();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Dokumen', style: AppTypography.sectionTitle),
          const SizedBox(height: AppSpacing.xs),
          Text(
            widget.description ?? 'Foto KTP, SIM, dan STNK akan diperiksa admin.',
            style: AppTypography.supporting,
          ),
          const SizedBox(height: AppSpacing.md),
          for (final entry in actionable)
            _DocumentRow(
              label: entry.value,
              document: _documentFor(documents, entry.key),
              busy: _busyKind == entry.key,
              disabled: _busyKind != null && _busyKind != entry.key,
              onUpload: () => _upload(entry.key),
            ),
        ],
      ),
    );
  }
}

DriverDocument? _documentFor(List<DriverDocument> documents, String kind) {
  for (final document in documents) {
    if (document.kind == kind) return document;
  }

  return null;
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow({
    required this.label,
    required this.document,
    required this.busy,
    required this.disabled,
    required this.onUpload,
  });

  final String label;
  final DriverDocument? document;
  final bool busy;
  final bool disabled;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    final (statusColor, statusLabel) = switch (document) {
      null => (AppColors.textSecondary, 'Belum diunggah'),
      final doc when doc.verified => (AppColors.primary, 'Terverifikasi'),
      final doc when doc.rejectionReason != null => (AppColors.error, 'Perlu diperbaiki'),
      _ => (AppColors.warning, 'Menunggu verifikasi'),
    };

    final rejected = document?.rejectionReason;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(statusLabel, style: TextStyle(fontSize: 12, color: statusColor)),
                if (rejected != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    rejected,
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (busy)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          else
            TextButton(
              onPressed: disabled ? null : onUpload,
              child: Text(document == null ? 'Unggah' : 'Ganti'),
            ),
        ],
      ),
    );
  }
}
