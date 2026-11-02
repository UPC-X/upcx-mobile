import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(
    this.message,
    this.status, [
    this.code,
    this.retryAfterSeconds,
    this.requestId,
  ]);

  final String message;
  final int status;

  /// Stable error code of the API, such as `deal.terms_changed`.
  final String? code;
  final int? retryAfterSeconds;
  final String? requestId;

  @override
  String toString() => message;
}

class ApiResponse {
  const ApiResponse(this.data, this.headers);

  final dynamic data;
  final Map<String, String> headers;

  String? header(String name) {
    final wanted = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == wanted) {
        return entry.value;
      }
    }
    return null;
  }
}

/// Refusals whose cause the API already explains: a support code adds nothing.
const _explainedFailures = {'mail.daily_quota', 'mail.monthly_quota'};

String userMessage(Object error) {
  if (error is TimeoutException) {
    return 'El servidor tardó demasiado en responder. Revisa si la operación se completó antes de reintentar.';
  }
  if (error is! ApiException) {
    return 'No se pudo conectar. Revisa tu conexión e inténtalo otra vez.';
  }
  return [
    error.message,
    if (error.retryAfterSeconds case final seconds? when seconds > 0)
      seconds > 120
          ? 'Reintenta en ${(seconds / 60).ceil()} min.'
          : 'Reintenta en $seconds s.',
    // The API sends students to Help, which only the website has.
    if (error.code == 'mail.monthly_quota')
      'Encuentra Ayuda en app.upcx.tech/ayuda.',
    if (error.status >= 500 &&
        error.requestId != null &&
        !_explainedFailures.contains(error.code))
      'Código para soporte: ${error.requestId}',
  ].join('\n');
}

class UpcxApi {
  UpcxApi({
    this.baseUrl = const String.fromEnvironment(
      'API_URL',
      defaultValue: 'http://127.0.0.1:8080',
    ),
    http.Client? client,
  }) : client = client ?? http.Client();

  final String baseUrl;
  final http.Client client;
  String? token;
  String language = 'es-419';
  void Function()? onUnauthorized;
  void Function()? onTermsRequired;

  final _blockChanges = StreamController<void>.broadcast();

  /// One event per block or unblock, for the lists that hide blocked people.
  Stream<void> get blockChanges => _blockChanges.stream;

  Future<void> setBlocked(String studentId, {required bool blocked}) async {
    await call(
      '/students/$studentId/block',
      method: blocked ? 'POST' : 'DELETE',
    );
    _blockChanges.add(null);
  }

  Map<String, String> get headers => {
    'X-UPCX-Client': 'mobile',
    'Accept-Language': language,
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<ApiResponse> send(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final base = Uri.parse('$baseUrl/api$path');
    final abort = Completer<void>();
    final request = http.AbortableRequest(
      method,
      query == null || query.isEmpty
          ? base
          : base.replace(queryParameters: query),
      abortTrigger: abort.future,
    );
    request.headers.addAll(headers);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _receive(
      request,
      abort,
      const Duration(seconds: 20),
    );
    final data = _decode(response.body);
    if (response.statusCode >= 400) {
      _signalRefusal(response.statusCode, _code(data));
      throw ApiException(
        _message(data, response.statusCode, 'Solicitud rechazada.'),
        response.statusCode,
        _code(data),
        _retryAfter(response),
        ApiResponse(null, response.headers).header('X-Request-Id'),
      );
    }
    return ApiResponse(data, response.headers);
  }

  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async => (await send(path, method: method, body: body)).data;

  /// Sends [filePath] as the multipart field `file` to `/api$path`, with the
  /// text [fields] next to it.
  Future<Map<String, dynamic>> uploadFile(
    String path,
    String filePath, {
    Map<String, String> fields = const {},
  }) async {
    final abort = Completer<void>();
    final request = http.AbortableMultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api$path'),
      abortTrigger: abort.future,
    );
    request.headers.addAll(headers);
    request.fields.addAll(fields);
    request.files.add(await http.MultipartFile.fromPath('file', filePath));
    final response = await _receive(
      request,
      abort,
      const Duration(seconds: 30),
    );
    final data = _decode(response.body);
    if (response.statusCode >= 400) {
      _signalRefusal(response.statusCode, _code(data));
      throw ApiException(
        _message(data, response.statusCode, 'No se pudo subir el archivo.'),
        response.statusCode,
        _code(data),
        _retryAfter(response),
        ApiResponse(null, response.headers).header('X-Request-Id'),
      );
    }
    return Map<String, dynamic>.from(data as Map);
  }

  Future<String> upload(String filePath) async =>
      (await uploadFile('/images', filePath))['id'] as String;

  String image(String id) => '$baseUrl/api/images/$id';

  /// Full URL for a server path such as /api/payment-evidences/{id}/image.
  String absolute(String path) => '$baseUrl$path';

  void close() {
    client.close();
    unawaited(_blockChanges.close());
  }

  void _signalRefusal(int status, String? code) {
    if (status == 401 && token != null) onUnauthorized?.call();
    if (code == 'terms.acceptance_required') onTermsRequired?.call();
  }

  Future<http.Response> _receive(
    http.BaseRequest request,
    Completer<void> abort,
    Duration limit,
  ) =>
      (() async {
        final response = await client.send(request);
        return http.Response.fromStream(response);
      })().timeout(
        limit,
        onTimeout: () {
          // The deadline includes headers and body; abort only this request, so other
          // requests sharing the client and the current session remain usable.
          if (!abort.isCompleted) abort.complete();
          throw TimeoutException('Response deadline exceeded', limit);
        },
      );

  static dynamic _decode(String body) {
    if (body.isEmpty) {
      return null;
    }
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  static String? _code(dynamic data) =>
      data is Map && data['code'] is String ? data['code'] as String : null;

  static int? _retryAfter(http.Response response) {
    final value = int.tryParse(
      ApiResponse(null, response.headers).header('Retry-After') ?? '',
    );
    return value != null && value >= 0 ? value : null;
  }

  static String _message(dynamic data, int status, String fallback) {
    if (data is Map && data['message'] is String) {
      return data['message'] as String;
    }
    if (status >= 500) {
      return 'El servidor no responde. Intenta de nuevo en un momento.';
    }
    return fallback;
  }
}
