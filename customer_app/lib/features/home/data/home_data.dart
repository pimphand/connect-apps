import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../../core/repositories/auth_repository.dart';

/// Greeting mengikuti jam perangkat.
String greetingFor(DateTime now) {
  final hour = now.hour;
  if (hour < 5) return 'Selamat malam';
  if (hour < 12) return 'Selamat pagi';
  if (hour < 17) return 'Selamat siang';
  if (hour < 21) return 'Selamat sore';
  return 'Selamat malam';
}

/// Profil penumpang (termasuk saldo ConnectPay) langsung dari `GET /api/v1/me`.
///
/// Saldo di kartu ConnectPay bisa berubah tanpa pengguna menyentuh aplikasinya (admin
/// menyetujui top up). Server mengabarkannya lewat push; profil dibaca sekali lagi saat
/// peristiwa itu tiba — bukan dengan pembacaan berkala (§5.3).
final homeProfileProvider = FutureProvider.autoDispose<ApiCustomerProfile>((ref) {
  final updates = ref.watch(pushNotificationsProvider).walletUpdated.listen((_) {
    ref.invalidateSelf();
  });
  ref.onDispose(updates.cancel);

  return ref.watch(authRepositoryProvider).me();
});

/// Layanan yang ditawarkan di beranda.
///
/// `ojek` sengaja tidak lagi ditampilkan: kartunya dihapus dari beranda supaya
/// pilihan motor tidak dobel. Backend tetap mengenal `ojek` (dipakai order lama
/// dan tarif yang sudah tersimpan), jadi menghapusnya di sini tidak merusak data
/// mana pun. `car` ditandai belum tersedia karena tidak pernah ditawarkan ke
/// driver (`OFFERABLE_SERVICE_TYPES` hanya `ojek` dan `motor`), supaya pengguna
/// tidak membuat order yang tidak akan pernah terambil.
final homeServicesProvider = Provider<List<ServiceType>>((ref) {
  return const [
    ServiceType(id: 'motor', name: 'Motor', description: 'Motor, tarif lebih lega', available: true),
    ServiceType(id: 'car', name: 'Mobil', description: 'Sampai 4 orang', available: false),
  ];
});
