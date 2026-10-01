import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/storage.dart';
import '../../../core/utils/formatters.dart';

/// Satuan jarak yang dipilih driver (§10.7).
///
/// Dipakai untuk **menampilkan** saja: server selalu berbicara meter, jadi konversinya
/// dilakukan di tepi tampilan. Menyimpan nilai hasil konversi di state mana pun hanya akan
/// membuat dua angka yang bisa berbeda pendapat soal jarak yang sama.
enum DistanceUnit { kilometers, miles }

extension DistanceUnitX on DistanceUnit {
  String get wire => this == DistanceUnit.miles ? 'mi' : 'km';

  String get label => this == DistanceUnit.miles ? 'Mil (mi)' : 'Kilometer (km)';
}

DistanceUnit distanceUnitFromWire(String? value) =>
    value == 'mi' ? DistanceUnit.miles : DistanceUnit.kilometers;

/// Preferensi lokal driver. Nilainya tidak dikirim ke server — ini murni tampilan.
class DriverSettings {
  const DriverSettings({this.distanceUnit = DistanceUnit.kilometers});

  final DistanceUnit distanceUnit;

  DriverSettings copyWith({DistanceUnit? distanceUnit}) =>
      DriverSettings(distanceUnit: distanceUnit ?? this.distanceUnit);
}

abstract final class _Keys {
  static const distanceUnit = 'settings.distance_unit';
}

/// Membaca preferensi sekali saat dibuat, lalu menyimpannya setiap kali berubah.
///
/// `LocalStorage` dipakai apa adanya (tanpa pembungkus async) karena `SharedPreferences`
/// sudah memuat semuanya di memori saat aplikasi start — tidak ada keadaan "sedang memuat"
/// yang perlu ditampilkan di layar Pengaturan.
class SettingsController extends StateNotifier<DriverSettings> {
  SettingsController(this._storage)
    : super(
        DriverSettings(
          distanceUnit: distanceUnitFromWire(_storage.getString(_Keys.distanceUnit)),
        ),
      );

  final LocalStorage _storage;

  void setDistanceUnit(DistanceUnit unit) {
    if (state.distanceUnit == unit) return;

    state = state.copyWith(distanceUnit: unit);
    _storage.setString(_Keys.distanceUnit, unit.wire);
  }
}

final settingsProvider = StateNotifierProvider<SettingsController, DriverSettings>(
  (ref) => SettingsController(ref.watch(localStorageProvider)),
);

/// Jarak untuk ditampilkan, mengikuti satuan pilihan driver.
///
/// `formatDistance` (di `core/utils/formatters.dart`) tetap menjadi bentuk meter/kilometer
/// standar yang dipakai bersama aplikasi penumpang; fungsi ini hanya lapisan di atasnya.
String formatDistanceIn(DistanceUnit unit, int meters) {
  if (unit == DistanceUnit.kilometers) return formatDistance(meters);

  final miles = meters / 1609.344;
  // Di bawah 0,1 mil angkanya menjadi "0,0 mi" dan kehilangan makna; kaki lebih terbaca
  // untuk sisa jarak yang pendek (mis. "200 kaki ke titik jemput").
  if (miles < 0.1) return '${(meters * 3.28084).round()} kaki';
  return '${miles.toStringAsFixed(1).replaceAll('.', ',')} mi';
}
