import 'dart:math';

final _random = Random.secure();

/// Membuat `Idempotency-Key` untuk endpoint tulis (`POST /orders`, `POST /orders/{id}/cancel`).
///
/// Server menyimpan hasil berdasarkan key ini, jadi **satu key = satu aksi pengguna**:
/// buat key sekali saat pengguna menekan tombol, simpan di state, dan pakai ulang
/// saat retry (mis. setelah jaringan putus) supaya order tidak dobel.
String newIdempotencyKey([String prefix = 'act']) {
  final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final entropy = List.generate(4, (_) => _random.nextInt(1 << 32).toRadixString(36)).join();

  return '$prefix-$timestamp-$entropy';
}
