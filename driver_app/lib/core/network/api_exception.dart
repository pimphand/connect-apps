import 'package:dio/dio.dart';

/// Kesalahan yang sudah diterjemahkan ke bahasa manusia.
///
/// Widget tidak pernah menampilkan exception mentah: semua kegagalan jaringan
/// lewat tipe ini (lihat `docs/flutter_customer_app_prompt.md` §27).
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.code,
    this.statusCode,
    this.details = const {},
  });

  /// Pesan siap tampil (Bahasa Indonesia).
  final String message;

  /// Kode bisnis dari server, mis. `ACTIVE_ORDER_EXISTS`, `IDEMPOTENCY_KEY_REQUIRED`.
  final String? code;

  /// Status HTTP; `null` kalau kegagalan terjadi sebelum respons diterima (offline).
  final int? statusCode;

  final Map<String, dynamic> details;

  bool get isUnauthorized => statusCode == 401;
  bool get isNotFound => statusCode == 404;

  /// Tidak ada koneksi / timeout — layar boleh menawarkan "Coba lagi".
  bool get isNetworkFailure => statusCode == null;

  /// Server menolak karena aturan bisnis (422/409/400), bukan karena bug.
  bool get isBusinessError =>
      statusCode != null && statusCode! >= 400 && statusCode! < 500;

  String? get retryAfterSeconds {
    final value = details['retry_after_seconds'];
    return value is num ? value.toString() : null;
  }

  @override
  String toString() => 'ApiException($statusCode${code == null ? '' : ' $code'}): $message';
}

/// Menerjemahkan kegagalan Dio menjadi [ApiException] dengan pesan Indonesia.
ApiException mapDioException(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const ApiException(
        message: 'Koneksi ke server terlalu lama. Periksa jaringanmu.',
        code: 'TIMEOUT',
      );
    case DioExceptionType.connectionError:
    case DioExceptionType.badCertificate:
      return const ApiException(
        message: 'Tidak ada koneksi internet',
        code: 'OFFLINE',
      );
    case DioExceptionType.cancel:
      return const ApiException(message: 'Permintaan dibatalkan', code: 'CANCELLED');
    case DioExceptionType.badResponse:
      break;
    case DioExceptionType.unknown:
      return const ApiException(message: 'Terjadi kesalahan', code: 'UNKNOWN');
  }

  final response = error.response;
  final status = response?.statusCode;
  final body = response?.data;
  final envelope = body is Map ? body['error'] : null;

  if (envelope is Map) {
    final code = envelope['code'];
    final message = envelope['message'];
    final details = envelope['details'];

    // Pesan validasi Zod (`details.field_errors`) lebih membantu daripada pesan generik.
    final fieldErrors = details is Map ? details['field_errors'] : null;
    final firstFieldError = fieldErrors is Map && fieldErrors.isNotEmpty
        ? fieldErrors.values.first
        : null;

    final serverMessage = message is String && message.trim().isNotEmpty
        ? message.trim()
        : null;

    return ApiException(
      message: serverMessage ?? (firstFieldError is String ? firstFieldError : _defaultMessage(status)),
      code: code is String ? code : null,
      statusCode: status,
      details: details is Map ? Map<String, dynamic>.from(details) : const {},
    );
  }

  return ApiException(message: _defaultMessage(status), statusCode: status);
}

String _defaultMessage(int? status) {
  if (status == 401) return 'Sesi berakhir, silakan masuk kembali';
  if (status == 403) return 'Kamu tidak punya akses ke data ini';
  if (status == 404) return 'Data tidak ditemukan';
  if (status == 409) return 'Perubahan tidak bisa dilakukan sekarang';
  if (status == 429) return 'Terlalu banyak permintaan, coba lagi sebentar';
  if (status != null && status >= 500) return 'Terjadi kesalahan pada server';
  return 'Terjadi kesalahan';
}
