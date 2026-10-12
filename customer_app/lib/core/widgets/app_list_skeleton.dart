import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_skeleton.dart';

/// Rangkaian [AppSkeleton] berbentuk kartu daftar — pengganti spinner-saja saat daftar
/// sedang dimuat (§5.2/§6 `docs/customer_app_redesign.md`).
///
/// `Column` (bukan `ListView`) supaya bisa dipakai baik sebagai body layar maupun sebagai
/// anak kolom di tengah halaman; jumlah itemnya sedikit supaya tidak meluber.
class AppListSkeleton extends StatelessWidget {
  const AppListSkeleton({super.key, this.items = 4, this.itemHeight = 76});

  final int items;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            AppSkeleton(height: itemHeight, radius: AppRadius.lg),
          ],
        ],
      ),
    );
  }
}
