import 'package:intl/intl.dart';

final _currency = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

const _monthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const _monthsLong = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// `12500` → `Rp 12.500`.
String formatRupiah(int amount) => _currency.format(amount);

/// Label metode bayar order.
///
/// `midtrans` ditulis server saat pembayaran order masuk lewat halaman Midtrans (staf yang
/// membuat tautannya); sebelumnya itu tidak pernah muncul. Nilai yang belum dikenal
/// ditampilkan apa adanya — lebih jujur daripada menebak, dan tidak menjatuhkan layar.
String paymentMethodLabel(String method) => switch (method) {
  'cash' => 'Tunai',
  'connectpay' => 'ConnectPay',
  'midtrans' => 'Midtrans',
  _ => method,
};

/// Manfaat voucher sebagai teks.
///
/// `discount` hanya terisi kalau API dipanggil dengan `?fare=` (server baru bisa
/// menghitung diskon setelah tarifnya diketahui). Tanpa tarif — mis. kartu voucher di
/// layar Promo — manfaatnya ditampilkan apa adanya: persentase untuk voucher
/// `percent`, nominal potongan untuk voucher `fixed`. Jangan mengira-ngira angka
/// diskon dari `value` persen.
String formatVoucherBenefit({
  required String type,
  required int value,
  int? discount,
}) {
  final computed = discount;
  if (computed != null) return formatRupiah(computed);

  return type == 'percent' ? '$value%' : formatRupiah(value);
}

/// Rata-rata penilaian driver: `4,8` (satu desimal, koma). Nilai mentah dibulatkan di
/// sini, bukan di API — server selalu mengirim angka apa adanya.
String formatRating(double rating) => rating.toStringAsFixed(1).replaceAll('.', ',');

/// Jarak untuk teks sisa perjalanan: `820 m` atau `3,7 km`.
String formatDistance(int meters) {
  if (meters < 1000) return '$meters m';
  return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

/// Perkiraan waktu tiba dari sisa detik: `4 menit`, `45 detik`, `1 jam 5 menit`.
String formatEta(int seconds) {
  if (seconds <= 0) return 'Tiba';
  if (seconds < 60) return '$seconds detik';

  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes menit';

  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours jam' : '$hours jam $rest menit';
}

String _two(int value) => value.toString().padLeft(2, '0');

/// Label zona dari offset: `WIB` (+7), `WITA` (+8), `WIT` (+9), selain itu `GMT+7`.
///
/// Indonesia punya tiga zona, dan offset perangkat adalah satu-satunya sumber yang
/// tersedia di klien — jam ponsel yang disetel di Mataram otomatis jadi WITA.
String timeZoneLabelForOffset(Duration offset) {
  if (offset == const Duration(hours: 7)) return 'WIB';
  if (offset == const Duration(hours: 8)) return 'WITA';
  if (offset == const Duration(hours: 9)) return 'WIT';

  final totalMinutes = offset.inMinutes;
  final sign = totalMinutes < 0 ? '-' : '+';
  final hours = totalMinutes.abs() ~/ 60;
  final minutes = totalMinutes.abs() % 60;

  return minutes == 0
      ? 'GMT$sign$hours'
      : 'GMT$sign$hours:${_two(minutes)}';
}

/// Label zona waktu perangkat untuk sebuah instan.
String timeZoneLabel(DateTime value) => timeZoneLabelForOffset(value.timeZoneOffset);

/// Waktu lokal singkat untuk riwayat: `12 Sep, 14:05 WIB`.
String formatDateTime(DateTime? value) {
  if (value == null) return '-';

  final local = value.toLocal();
  return '${local.day} ${_monthsShort[local.month - 1]}, '
      '${_two(local.hour)}:${_two(local.minute)} ${timeZoneLabel(local)}';
}

/// Tanggal panjang: `12 September 2026`.
String formatDate(DateTime? value) {
  if (value == null) return '-';

  final local = value.toLocal();
  return '${local.day} ${_monthsLong[local.month - 1]} ${local.year}';
}

String formatClock(DateTime? value) {
  if (value == null) return '-';

  final local = value.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}
