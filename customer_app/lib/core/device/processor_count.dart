// Jumlah core CPU dari `dart:io`, dengan varian web.
//
// `dart:io` tidak bisa dikompilasi untuk web, jadi file ini memilih implementasi
// saat kompilasi: `processor_count_io.dart` di perangkat, `processor_count_stub.dart`
// di browser. Pemanggil cukup memakai `processorCount()` dan menerima `null` bila
// platform tidak menyediakannya.
export 'processor_count_stub.dart'
    if (dart.library.io) 'processor_count_io.dart';
