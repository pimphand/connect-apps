import 'package:flutter/material.dart';

import '../data/saved_address.dart';

/// Ikon untuk tiap jenis alamat.
///
/// Satu tempat supaya beranda dan layar Alamat tersimpan tidak menggambar ikon yang
/// berbeda untuk jenis yang sama.
IconData iconForAddressKind(SavedAddressKind kind) => switch (kind) {
  SavedAddressKind.home => Icons.home_outlined,
  SavedAddressKind.office => Icons.business_outlined,
  SavedAddressKind.other => Icons.place_outlined,
};

/// Nama baku jenis alamat — dipakai sebagai isian awal saat menyimpan alamat baru.
String labelForAddressKind(SavedAddressKind kind) => switch (kind) {
  SavedAddressKind.home => 'Rumah',
  SavedAddressKind.office => 'Kantor',
  SavedAddressKind.other => 'Lainnya',
};
