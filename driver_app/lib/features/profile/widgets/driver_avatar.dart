import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../../core/network/token_store.dart';
import '../../../core/theme/app_theme.dart';

/// Avatar driver: foto profil kalau ada, huruf awal nama kalau belum.
///
/// Satu widget, bukan dua cabang di setiap layar, supaya aturan memuat fotonya tidak
/// terduplikasi: server bisa mengirim URL absolut (bucket R2 publik) **atau** jalur relatif
/// milik Worker (keadaan dev), dan hanya jalur relatif yang butuh bearer token. Perbedaan itu
/// diselesaikan di sini, jadi layar cukup menyerahkan `photoUrl` apa adanya.
///
/// Versi foto ada di dalam URL (`?v=…` saat dilayani Worker), jadi mengganti foto menghasilkan
/// URL baru dan `Image.network` memuatnya ulang tanpa perlu kunci cache manual.
///
/// Avatar ini murni tampilan: ia sengaja **tidak** punya `onTap`. Foto profil diatur admin,
/// jadi satu-satunya aksi yang dulu bisa dipasang di sini — membuka pemilih berkas — sudah
/// tidak ada, dan membiarkan callback-nya hanya akan mengundang layar lain memasang aksi yang
/// tidak diizinkan server.
class DriverAvatar extends ConsumerWidget {
  const DriverAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.size = 64,
  });

  final String name;
  final String? photoUrl;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(width: size, height: size, child: _content(ref, photoUrl));
  }

  Widget _content(WidgetRef ref, String? url) {
    if (url == null) return _initial();

    return ClipOval(
      child: Image.network(
        AppConfig.absoluteUrl(url),
        width: size,
        height: size,
        fit: BoxFit.cover,
        // Hanya jalur relatif yang butuh token; URL bucket publik tidak ada urusannya dengan
        // sesi, dan mengirim Authorization ke sana sia-sia.
        headers: url.startsWith('/') ? _authHeaders(ref) : null,
        // Foto gagal dimuat (jaringan, objek hilang) tidak boleh membuat layar kosong —
        // yang tampil kembali avatar bawaan, sama seperti kalau belum mengunggah.
        errorBuilder: (context, error, stackTrace) => _initial(),
      ),
    );
  }

  Map<String, String>? _authHeaders(WidgetRef ref) {
    final token = ref.watch(tokenStoreProvider).accessToken;
    return token == null || token.isEmpty ? null : {'Authorization': 'Bearer $token'};
  }

  Widget _initial() {
    final trimmed = name.trim();

    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppColors.primaryLight,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: trimmed.isEmpty
          ? Icon(Icons.person, color: AppColors.primary, size: size * 0.5)
          : Text(
              trimmed.substring(0, 1).toUpperCase(),
              style: TextStyle(
                fontSize: size * 0.4,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
    );
  }
}
