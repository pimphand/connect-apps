import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config.dart';
import 'api_exception.dart';
import 'token_store.dart';

/// Satu halaman hasil endpoint list (`GET /api/v1/orders`).
class ApiPage<T> {
  const ApiPage({
    required this.items,
    required this.hasMore,
    required this.nextCursor,
  });

  final List<T> items;
  final bool hasMore;
  final String? nextCursor;
}

/// Pembungkus Dio untuk seluruh kontrak `/api/v1`.
///
/// Tanggung jawab:
/// 1. Menempelkan `Authorization: Bearer …` dari [TokenStore].
/// 2. Membuka envelope `{ data, meta }` supaya repository menerima data mentahnya.
/// 3. Menyegarkan token **sekali** saat server menjawab 401, lalu mengulang request.
/// 4. Mengubah semua kegagalan menjadi [ApiException] berbahasa Indonesia.
class ApiClient {
  ApiClient(this._dio, {required this.tokenStore}) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = tokenStore.accessToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStore tokenStore;

  /// Dio polos (tanpa interceptor) khusus menukar refresh token.
  late final Dio _bare = Dio(_dio.options.copyWith());

  /// Request yang sedang menunggu refresh, supaya 401 beruntun hanya memicu satu refresh.
  Future<bool>? _refreshInFlight;

  /// Endpoint yang 401-nya berarti kredensial salah, bukan token kedaluwarsa.
  ///
  /// Login driver ikut di sini: tanpa itu, satu salah ketik kata sandi akan memicu
  /// percobaan refresh token lalu membersihkan sesi — dan pengguna tidak pernah tahu
  /// bahwa yang salah sebenarnya sandinya, bukan sesinya.
  static const _publicPaths = <String>[
    '/api/v1/auth/refresh',
    '/api/v1/auth/login',
    '/api/v1/auth/register',
    '/api/v1/driver/auth/login',
  ];

  Future<Map<String, dynamic>> getJson(String path, {Map<String, dynamic>? query}) async {
    return (await _send(() => _dio.get<dynamic>(path, queryParameters: query))).asMap();
  }

  Future<List<T>> getList<T>(
    String path, {
    Map<String, dynamic>? query,
    required T Function(Map<String, dynamic> json) parse,
  }) async {
    final page = await getPage<T>(path, query: query, parse: parse);
    return page.items;
  }

  Future<ApiPage<T>> getPage<T>(
    String path, {
    Map<String, dynamic>? query,
    required T Function(Map<String, dynamic> json) parse,
  }) async {
    final body = await _send(() => _dio.get<dynamic>(path, queryParameters: query));
    final items = body.rawData;
    final meta = body.meta;
    final nextCursor = meta['next_cursor'];

    return ApiPage<T>(
      items: items is List
          ? items
                .whereType<Map>()
                .map((item) => parse(Map<String, dynamic>.from(item)))
                .toList(growable: false)
          : const [],
      hasMore: meta['has_more'] == true,
      nextCursor: nextCursor is String ? nextCursor : null,
    );
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    return (await _send(
      () => _dio.post<dynamic>(
        path,
        data: body,
        options: Options(headers: _idempotencyHeader(idempotencyKey)),
      ),
    )).asMap();
  }

  /// `DELETE` dengan body opsional.
  ///
  /// Sebagian pencabutan butuh identitas di body, bukan di path — mis. melupakan token
  /// perangkat (`{"token": …}`). Mengirimnya lewat query dikhawatirkan bocor ke log server,
  /// jadi body yang dipakai.
  Future<Map<String, dynamic>> deleteJson(String path, {Object? body}) async {
    return (await _send(() => _dio.delete<dynamic>(path, data: body))).asMap();
  }

  Future<void> postVoid(String path, {Object? body, String? idempotencyKey}) async {
    await _send(
      () => _dio.post<dynamic>(
        path,
        data: body,
        options: Options(headers: _idempotencyHeader(idempotencyKey)),
      ),
      allowEmpty: true,
    );
  }

  /// Mengunggah satu berkas sebagai `multipart/form-data` (dipakai gambar chat).
  ///
  /// Nama field dan nama berkas dikirim apa adanya karena server **tidak** mempercayai
  /// keduanya untuk menentukan format: yang menentukan adalah pembacaan kepala berkas di sisi
  /// server (`admin_api/src/lib/image.ts`). `contentType` di sini hanya membantu alat bantu
  /// jaringan saat membaca lalu lintasnya.
  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required String field,
    required List<int> bytes,
    required String filename,
    String? contentType,
  }) async {
    final form = FormData.fromMap({
      field: MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: contentType == null
            ? null
            : DioMediaType.parse(contentType),
      ),
    });

    return (await _send(() => _dio.post<dynamic>(path, data: form))).asMap();
  }

  Map<String, String>? _idempotencyHeader(String? key) =>
      key == null ? null : {'Idempotency-Key': key};

  /// Mengirim request, membuka envelope, dan mengulang sekali setelah refresh token.
  Future<_Envelope> _send(
    Future<Response<dynamic>> Function() send, {
    bool allowEmpty = false,
  }) async {
    try {
      return _Envelope(await send());
    } on DioException catch (error) {
      final path = error.requestOptions.path;

      if (error.response?.statusCode == 401 && !isPublicPath(path)) {
        if (await _refreshToken()) {
          try {
            return _Envelope(await send());
          } on DioException catch (retryError) {
            throw mapDioException(retryError);
          }
        }
      }

      if (allowEmpty && error.response?.statusCode == 204) return _Envelope(null);
      throw mapDioException(error);
    }
  }

  /// `true` bila token berhasil disegarkan.
  Future<bool> _refreshToken() async {
    final refreshToken = tokenStore.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      await tokenStore.clear();
      return false;
    }

    // Single-flight: beberapa 401 bersamaan berbagi satu kali refresh.
    return _refreshInFlight ??= _performRefresh(refreshToken).whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<bool> _performRefresh(String refreshToken) async {
    try {
      final response = await _bare.post<dynamic>(
        '/api/v1/auth/refresh',
        data: {'refresh_token': refreshToken},
      );

      final body = response.data;
      final data = body is Map ? body['data'] : null;
      if (data is! Map) return false;

      final access = data['access_token'];
      final refresh = data['refresh_token'];
      final expiresIn = data['expires_in'];
      if (access is! String || refresh is! String) return false;

      await tokenStore.save(
        TokenPair(
          accessToken: access,
          refreshToken: refresh,
          expiresAt: DateTime.now().add(
            Duration(seconds: expiresIn is num ? expiresIn.toInt() : 900),
          ),
        ),
      );
      return true;
    } on DioException {
      await tokenStore.clear();
      return false;
    }
  }

  /// Dipakai untuk menandai bahwa endpoint ini publik (tidak memicu refresh).
  static bool isPublicPath(String path) => _publicPaths.any(path.endsWith);
}

/// Envelope mentah `{ data, meta }` dari server.
class _Envelope {
  _Envelope(Response<dynamic>? response)
    : _body = response?.data is Map
          ? Map<String, dynamic>.from(response!.data as Map)
          : const <String, dynamic>{};

  final Map<String, dynamic> _body;

  dynamic get rawData => _body['data'];

  Map<String, dynamic> get meta => _body['meta'] is Map
      ? Map<String, dynamic>.from(_body['meta'] as Map)
      : const <String, dynamic>{};

  Map<String, dynamic> asMap() {
    if (_body.isEmpty) {
      throw const ApiException(
        message: 'Respons server kosong',
        code: 'EMPTY_RESPONSE',
      );
    }

    final data = _body['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return _body;
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        headers: {'Accept': 'application/json'},
      ),
    ),
    tokenStore: ref.watch(tokenStoreProvider),
  );
});
