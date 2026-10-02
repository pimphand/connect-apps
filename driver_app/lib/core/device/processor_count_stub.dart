/// Varian web: `dart:io` tidak tersedia, jadi jumlah core dilaporkan peramban
/// lewat `WebBrowserInfo.hardwareConcurrency` (lihat `device_info_service.dart`).
int? processorCount() => null;
