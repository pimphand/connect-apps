// Hitung mundur jendela tawaran: ambang, kalimat, dan bagian sisa ditentukan di satu tempat.
//
// Dipisah dari widget (seperti `offerAcceptOutcome`) supaya ambang "sebentar lagi habis" bisa
// diuji tanpa membangun layar. Jam yang dipakai adalah jam **lokal** perangkat dan hanya untuk
// tampilan: yang menentukan tawaran benar-benar habis tetap server (alarm + event
// `order.removed`).

/// Tingkat kegentingan sisa waktu tawaran.
enum OfferCountdownUrgency { calm, soon, critical }

/// Di bawah sisa detik ini kalimatnya menegaskan bahwa keputusan harus segera diambil.
const int offerExpirySoonSeconds = 5;

/// Di bawah sisa detik ini jendelanya praktis habis — waktunya berubah menjadi merah.
const int offerExpiryCriticalSeconds = 3;

/// Tampilan satu hitung mundur pada satu titik waktu.
class OfferCountdownView {
  const OfferCountdownView({
    required this.seconds,
    required this.label,
    required this.hint,
    required this.urgency,
    required this.fraction,
  });

  /// Sisa detik **dibulatkan ke atas**: 14,9 detik tampil "15 detik", bukan "14", supaya
  /// angka pertama yang dilihat driver adalah panjang jendelanya.
  final int seconds;

  /// Kalimat utama, mis. "Tersisa 15 detik".
  final String label;

  /// Kalimat penegas saat jendelanya mendesak; `null` selagi masih longgar.
  final String? hint;

  final OfferCountdownUrgency urgency;

  /// Sisa bagian jendela (0..1) untuk bilah di bawah angkanya.
  final double fraction;

  /// `true` kalau jendelanya sudah lewat — pemanggil menyembunyikan kartunya, bukan
  /// menampilkan hitung mundur nol.
  static bool isExpired({required DateTime expiresAt, required DateTime now}) =>
      !expiresAt.isAfter(now);

  /// [total] = panjang jendela saat kartu pertama terlihat; dipakai sebagai penyebut bilah.
  /// Nilai yang tidak masuk akal (nol atau lebih kecil dari sisa waktu) tidak pernah membuat
  /// bilahnya melewati penuh atau membagi nol.
  static OfferCountdownView from({
    required DateTime expiresAt,
    required DateTime now,
    required Duration total,
  }) {
    final remainingMs = expiresAt.difference(now).inMilliseconds;
    final clampedMs = remainingMs < 0 ? 0 : remainingMs;
    final totalMs = total.inMilliseconds > 0 ? total.inMilliseconds : 1;
    final seconds = (clampedMs / 1000).ceil();
    final urgency = _urgencyFor(seconds);

    return OfferCountdownView(
      seconds: seconds,
      label: 'Tersisa $seconds detik',
      hint: switch (urgency) {
        OfferCountdownUrgency.calm => null,
        OfferCountdownUrgency.soon => 'Segera putuskan',
        OfferCountdownUrgency.critical => 'Hampir habis',
      },
      urgency: urgency,
      fraction: (clampedMs / totalMs).clamp(0.0, 1.0).toDouble(),
    );
  }

  static OfferCountdownUrgency _urgencyFor(int seconds) {
    if (seconds <= offerExpiryCriticalSeconds) return OfferCountdownUrgency.critical;
    if (seconds <= offerExpirySoonSeconds) return OfferCountdownUrgency.soon;

    return OfferCountdownUrgency.calm;
  }
}
