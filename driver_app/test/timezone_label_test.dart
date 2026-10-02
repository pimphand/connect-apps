// Waktu dari server selalu UTC dan ditampilkan dalam waktu lokal perangkat.
// Label zona membuat asal waktunya jelas: ponsel di Jawa → WIB, di Lombok → WITA.

import 'package:flutter_test/flutter_test.dart';

import 'package:connect_driver/core/utils/formatters.dart';

void main() {
  test('offset tiga zona Indonesia memakai singkatannya', () {
    expect(timeZoneLabelForOffset(const Duration(hours: 7)), 'WIB');
    expect(timeZoneLabelForOffset(const Duration(hours: 8)), 'WITA');
    expect(timeZoneLabelForOffset(const Duration(hours: 9)), 'WIT');
  });

  test('offset lain ditampilkan sebagai GMT', () {
    expect(timeZoneLabelForOffset(Duration.zero), 'GMT+0');
    expect(timeZoneLabelForOffset(const Duration(hours: 5, minutes: 30)), 'GMT+5:30');
    expect(timeZoneLabelForOffset(const Duration(hours: -3)), 'GMT-3');
  });
}
