import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'processor_count.dart';

/// Mengumpulkan metadata perangkat untuk audit login (`login_attempts` di backend):
/// platform, merek/model, versi OS, versi aplikasi, dan jumlah core CPU.
///
/// Semua pembacaan plugin dibungkus `try/catch`: di `flutter test` plugin platform tidak
/// tersedia, dan login tidak boleh gagal hanya karena info perangkat tidak bisa dibaca.
/// Karena itu hasilnya selalu map (bisa kosong), dan kunci bernilai kosong dibuang supaya
/// server tidak menerima `null` untuk field opsional.
class DeviceInfoService {
  DeviceInfoService({DeviceInfoPlugin? deviceInfo})
    : _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  final DeviceInfoPlugin _deviceInfo;

  Future<Map<String, dynamic>> collect() async {
    final device = <String, dynamic>{};

    try {
      if (kIsWeb) {
        final info = await _deviceInfo.webBrowserInfo;
        device.addAll({
          'platform': 'web',
          'os_name': info.platform,
          'model': info.userAgent,
          'cpu_cores': info.hardwareConcurrency,
        });
      } else {
        switch (defaultTargetPlatform) {
          case TargetPlatform.android:
            final info = await _deviceInfo.androidInfo;
            device.addAll({
              'platform': 'android',
              'brand': info.brand,
              'model': info.model,
              'os_name': 'Android',
              'os_version': info.version.release,
              'cpu_cores': processorCount(),
            });
          case TargetPlatform.iOS:
            final info = await _deviceInfo.iosInfo;
            device.addAll({
              'platform': 'ios',
              'brand': 'Apple',
              'model': info.modelName,
              'os_name': info.systemName,
              'os_version': info.systemVersion,
              'cpu_cores': processorCount(),
            });
          case TargetPlatform.macOS:
            final info = await _deviceInfo.macOsInfo;
            device.addAll({
              'platform': 'macos',
              'brand': 'Apple',
              'model': info.model,
              'os_name': 'macOS',
              'os_version': info.osRelease,
              'cpu_cores': info.activeCPUs,
            });
          case TargetPlatform.windows:
            final info = await _deviceInfo.windowsInfo;
            device.addAll({
              'platform': 'windows',
              'model': info.productName,
              'os_name': 'Windows',
              'os_version':
                  '${info.majorVersion}.${info.minorVersion}.${info.buildNumber}',
              'cpu_cores': info.numberOfCores,
            });
          case TargetPlatform.linux:
            final info = await _deviceInfo.linuxInfo;
            device.addAll({
              'platform': 'linux',
              'model': info.prettyName,
              'os_name': info.name,
              'os_version': info.version,
              'cpu_cores': processorCount(),
            });
          case TargetPlatform.fuchsia:
            device['platform'] = 'fuchsia';
        }
      }
    } catch (_) {
      // Plugin platform tidak tersedia (mis. pengujian) — kirim info seadanya.
    }

    final appVersion = await _appVersion();
    if (appVersion != null) device['app_version'] = appVersion;

    // Server memvalidasi field ini opsional; `null`/string kosong justru ditolak, jadi
    // yang tidak terbaca dibuang, bukan dikirim sebagai null.
    device.removeWhere(
      (key, value) => value == null || (value is String && value.isEmpty),
    );

    return device;
  }

  Future<String?> _appVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version.isEmpty ? null : info.version;
    } catch (_) {
      return null;
    }
  }
}

final deviceInfoServiceProvider = Provider<DeviceInfoService>(
  (ref) => DeviceInfoService(),
);
