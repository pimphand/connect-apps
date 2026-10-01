import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Adapter Dio tiruan: merekam setiap request dan membalas dari fungsi yang diberikan.
///
/// Dipakai supaya pengujian repository memeriksa **permintaan yang benar-benar dikirim**
/// (path, metode, query, body, header) — bukan hanya model hasil parse. Pola ini juga yang
/// membuat pengujian tidak membutuhkan server: repository tetap diuji pada lapisan HTTP-nya,
/// dan tidak ada jalur alternatif (mock repository) yang bisa berbeda perilaku dengan rilis.
class FakeHttpClientAdapter implements HttpClientAdapter {
  FakeHttpClientAdapter(this._responder);

  final Future<ResponseBody> Function(RequestOptions options) _responder;

  final List<RequestOptions> requests = [];

  RequestOptions get lastRequest => requests.last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return _responder(options);
  }

  @override
  void close({bool force = false}) {}
}

/// Balasan JSON apa pun pada status tertentu.
ResponseBody jsonBody(int statusCode, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  statusCode,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

/// Envelope sukses `{ data, meta }` seperti yang dikirim server.
ResponseBody envelopeBody(Object? data, {Map<String, dynamic>? meta}) =>
    jsonBody(200, {'data': data, 'meta': ?meta});

/// Envelope gagal `{ error: { code, message, details } }`.
ResponseBody errorBody(
  int statusCode, {
  required String code,
  String message = 'Gagal',
  Map<String, dynamic>? details,
}) => jsonBody(statusCode, {
  'error': {
    'code': code,
    'message': message,
    'details': ?details,
  },
});
