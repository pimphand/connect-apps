import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Header yang menempel di tepi atas layar peta: tombol kembali, judul, subjudul, dan
/// satu slot aksi opsional.
///
/// Kenapa dipisah jadi widget sendiri: tiap layar peta dulu menyusun bar-nya masing-masing
/// lalu menaruh tombol kembali sebagai `Positioned` **terpisah** tepat di atas bar itu —
/// hasilnya tombol mengambang menimpa judulnya sendiri ("MENCARI DRIVER" separuh tertutup).
/// Di sini tombol kembali adalah bagian dari baris yang sama, jadi tumpang tindih seperti
/// itu tidak mungkin terulang di layar peta berikutnya.
///
/// Indikator koneksi realtime **tidak** ditampilkan di sini: saat semuanya normal, penumpang
/// tidak perlu tahu soal socket, dan kalau sambungannya bermasalah hal itu sudah muncul
/// sebagai pesan kesalahan di kartu bawah.
class MapHeader extends StatelessWidget {
  const MapHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.leading,
    this.trailing,
    this.backgroundColor = AppColors.primaryDark,
  });

  /// Judul utama, mis. `Menuju titik jemput`.
  final String title;

  /// Baris kedua yang lebih kecil, biasanya kode order.
  final String? subtitle;

  /// Null = tanpa tombol kembali (mis. layar yang tidak bisa ditinggalkan).
  final VoidCallback? onBack;

  /// Ikon atau indikator kecil di depan judul (spinner saat mencari driver, dsb).
  final Widget? leading;

  /// Aksi di ujung kanan bar.
  final Widget? trailing;

  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              if (onBack != null)
                IconButton(
                  onPressed: onBack,
                  tooltip: 'Kembali',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Colors.white70),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
