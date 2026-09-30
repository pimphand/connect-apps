import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/repositories/auth_repository.dart';

/// Shortcut lokasi yang disimpan di perangkat.
///
/// Backend belum punya endpoint "lokasi favorit", jadi daftar ini masih lokal
/// (dicatat di `PROGRESS.md` sebagai pekerjaan lanjutan).
class SavedLocation {
  const SavedLocation({
    required this.name,
    required this.address,
    required this.icon,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String address;
  final IconData icon;
  final double latitude;
  final double longitude;

  ApiLocation toApiLocation() => ApiLocation(address: address, lat: latitude, lng: longitude);
}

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
final homeProfileProvider = FutureProvider.autoDispose<ApiCustomerProfile>((ref) {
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

final savedLocationsProvider = Provider<List<SavedLocation>>((ref) {
  return const [
    SavedLocation(
      name: 'Kantor',
      address: 'Gedung Prima, Bandung',
      icon: Icons.business,
      latitude: -6.9147,
      longitude: 107.6098,
    ),
    SavedLocation(
      name: 'Rumah',
      address: 'Jl. Melati No. 14, Bandung',
      icon: Icons.home,
      latitude: -6.9271,
      longitude: 107.6330,
    ),
  ];
});
