import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';

/// Provides a configured [Dio] instance for all API requests.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Accept': 'application/json'},
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = ref.read(authTokenProvider);
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) {
        final message = _mapError(error);
        handler.next(
          DioException(
            requestOptions: error.requestOptions,
            error: message,
            type: error.type,
          ),
        );
      },
    ),
  );

  return dio;
});

/// Simple in-memory holder for an auth token (see core/storage for persistence).
final authTokenProvider = Provider<String?>((ref) => null);

String _mapError(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return 'Tidak ada koneksi internet';
    case DioExceptionType.connectionError:
      return 'Tidak ada koneksi internet';
    case DioExceptionType.badResponse:
      final status = error.response?.statusCode;
      if (status == 401) return 'Sesi berakhir, silakan masuk kembali';
      if (status == 404) return 'Data tidak ditemukan';
      if (status != null && status >= 500) {
        return 'Terjadi kesalahan pada server';
      }
      return 'Terjadi kesalahan';
    default:
      return 'Terjadi kesalahan';
  }
}
