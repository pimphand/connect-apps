// Login tidak boleh gagal hanya karena info perangkat tidak bisa dibaca. Di `flutter test`
// plugin platform memang tidak tersedia, jadi kondisi itu justru menguji jalur cadangannya.

import 'package:flutter_test/flutter_test.dart';

import 'package:connect_driver/core/device/device_info_service.dart';

void main() {
  test('collect tidak melempar walau plugin platform tidak tersedia', () async {
    final info = await DeviceInfoService().collect();

    expect(info, isA<Map<String, dynamic>>());
    expect(info.values.where((value) => value == null), isEmpty);
    expect(
      info.values.where((value) => value is String && value.isEmpty),
      isEmpty,
      reason: 'field kosong dibuang supaya server tidak menerima null',
    );
  });
}
