import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message, this.status, [this.code]);

  final String message;
  final int status;

  /// Stable error code of the API, such as `deal.terms_changed`.
  final String? code;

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

String userMessage(Object error) => error is ApiException
    ? error.message
    : 'No se pudo conectar. Revisa tu conexión e inténtalo otra vez.';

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
  void Function()? onUnauthorized;

  Map<String, String> get headers => {
    'X-UPCX-Client': 'mobile',
    'Accept-Language': 'es-419',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<ApiResponse> send(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final base = Uri.parse('$baseUrl/api$path');
    final request = http.Request(
      method,
      query == null || query.isEmpty
          ? base
          : base.replace(queryParameters: query),
    );
    request.headers.addAll(headers);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 20)),
    );
    final data = _decode(response.body);
    if (response.statusCode >= 400) {
      if (response.statusCode == 401 && token != null) {
        onUnauthorized?.call();
      }
      throw ApiException(
        _message(data, response.statusCode, 'Solicitud rechazada.'),
        response.statusCode,
        _code(data),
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
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api$path'),
    );
    request.headers.addAll(headers);
    request.fields.addAll(fields);
    request.files.add(await http.MultipartFile.fromPath('file', filePath));
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 30)),
    );
    final data = _decode(response.body);
    if (response.statusCode >= 400) {
      if (response.statusCode == 401 && token != null) {
        onUnauthorized?.call();
      }
      throw ApiException(
        _message(data, response.statusCode, 'No se pudo subir el archivo.'),
        response.statusCode,
        _code(data),
      );
    }
    return Map<String, dynamic>.from(data as Map);
  }

  Future<String> upload(String filePath) async =>
      (await uploadFile('/images', filePath))['id'] as String;

  String image(String id) => '$baseUrl/api/images/$id';

  /// Full URL for a server path such as /api/payment-evidences/{id}/image.
  String absolute(String path) => '$baseUrl$path';

  void close() => client.close();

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
