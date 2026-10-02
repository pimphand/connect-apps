import '../../../core/models/api_models.dart';

/// Jenis alamat tersimpan.
///
/// Disimpan sebagai nama enum (bukan `IconData`) supaya bisa ditulis ke
/// `SharedPreferences` dan dibaca kembali — ikonnya ditentukan di lapisan tampilan.
enum SavedAddressKind { home, office, other }

/// Alamat favorit penumpang yang disimpan **di perangkat**.
///
/// Backend belum punya endpoint alamat, jadi daftar ini hidup di `SharedPreferences`
/// (lihat `saved_addresses_data.dart`). Model ini murni Dart — tidak menyentuh Flutter —
/// supaya penulisan/pembacaannya bisa diuji tanpa widget.
class SavedAddress {
  const SavedAddress({
    required this.id,
    required this.label,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.kind = SavedAddressKind.other,
  });

  final String id;

  /// Nama yang diketik pengguna, mis. "Rumah" atau "Kantor".
  final String label;

  /// Alamat lengkap yang dipakai sebagai titik tujuan saat memesan.
  final String address;

  final double latitude;
  final double longitude;
  final SavedAddressKind kind;

  ApiLocation toApiLocation() => ApiLocation(address: address, lat: latitude, lng: longitude);

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'address': address,
    'lat': latitude,
    'lng': longitude,
    'kind': kind.name,
  };

  factory SavedAddress.fromJson(Map<String, dynamic> json) {
    return SavedAddress(
      id: json['id'] as String,
      label: json['label'] as String,
      address: json['address'] as String,
      latitude: (json['lat'] as num).toDouble(),
      longitude: (json['lng'] as num).toDouble(),
      // Jenis yang tidak dikenal (mis. format lama) jatuh ke `other`, bukan melempar.
      kind: SavedAddressKind.values.firstWhere(
        (kind) => kind.name == json['kind'],
        orElse: () => SavedAddressKind.other,
      ),
    );
  }
}
