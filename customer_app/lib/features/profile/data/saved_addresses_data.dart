import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'saved_address.dart';

/// Penyimpanan alamat tersimpan.
///
/// Dipisah sebagai antarmuka supaya pengujian bisa menukarnya dengan versi in-memory —
/// tanpa itu, uji alamat harus benar-benar menyentuh `SharedPreferences` perangkat.
abstract class SavedAddressStore {
  Future<List<SavedAddress>> read();

  Future<void> write(List<SavedAddress> addresses);
}

/// Implementasi produksi: satu kunci `SharedPreferences` berisi JSON daftar alamat.
class SharedPreferencesSavedAddressStore implements SavedAddressStore {
  const SharedPreferencesSavedAddressStore();

  static const _key = 'saved_addresses_v1';

  @override
  Future<List<SavedAddress>> read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];

      return decoded
          .whereType<Map>()
          .map((item) => SavedAddress.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } catch (_) {
      // Data rusak (mis. format lama) diperlakukan sebagai "belum ada alamat" — pengguna
      // tidak boleh terhalang layar kosong karena berkasnya sendiri tidak terbaca.
      return const [];
    }
  }

  @override
  Future<void> write(List<SavedAddress> addresses) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(addresses.map((address) => address.toJson()).toList()),
    );
  }
}

final savedAddressStoreProvider = Provider<SavedAddressStore>((ref) {
  return const SharedPreferencesSavedAddressStore();
});

/// Daftar alamat tersimpan, dibaca sekali saat pertama dipakai lalu dijaga di memori.
///
/// Setiap perubahan ditulis kembali ke perangkat lebih dulu (`state` baru diumumkan setelah
/// penyimpanan berhasil) supaya tampilan tidak pernah menampilkan alamat yang tidak tersimpan.
class SavedAddressesController extends AsyncNotifier<List<SavedAddress>> {
  @override
  Future<List<SavedAddress>> build() {
    return ref.read(savedAddressStoreProvider).read();
  }

  Future<void> add(SavedAddress address) {
    return _update((current) => [...current, address]);
  }

  Future<void> replace(SavedAddress address) {
    return _update(
      (current) => [
        for (final item in current) if (item.id == address.id) address else item,
      ],
    );
  }

  Future<void> remove(String id) {
    return _update((current) => current.where((item) => item.id != id).toList(growable: false));
  }

  Future<void> _update(List<SavedAddress> Function(List<SavedAddress> current) change) async {
    final current = state.valueOrNull ?? const <SavedAddress>[];
    final next = change(current);

    await ref.read(savedAddressStoreProvider).write(next);
    state = AsyncData(next);
  }
}

final savedAddressesProvider =
    AsyncNotifierProvider<SavedAddressesController, List<SavedAddress>>(
      SavedAddressesController.new,
    );
