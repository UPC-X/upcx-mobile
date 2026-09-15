import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int status;
  ApiException(this.message, this.status);
  @override
  String toString() => message;
}

class UpcxApi {
  final String baseUrl;
  final http.Client client;
  String? token;
  UpcxApi({
    this.baseUrl = const String.fromEnvironment(
      'API_URL',
      defaultValue: 'http://127.0.0.1:8080',
    ),
    http.Client? client,
  }) : client = client ?? http.Client();
  Map<String, String> get headers => {
    'X-UPCX-Client': 'mobile',
    if (token != null) 'Authorization': 'Bearer $token',
  };
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final request = http.Request(method, Uri.parse('$baseUrl/api$path'));
    request.headers.addAll(headers);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 20)),
    );
    dynamic data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {
      data = {};
    }
    if (response.statusCode >= 400) {
      throw ApiException(
        data is Map
            ? data['message'] ?? 'Solicitud rechazada.'
            : 'Solicitud rechazada.',
        response.statusCode,
      );
    }
    return data;
  }

  Future<String> upload(String path) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/images'),
    );
    request.headers.addAll(headers);
    request.files.add(await http.MultipartFile.fromPath('file', path));
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 30)),
    );
    final data = jsonDecode(response.body);
    if (response.statusCode >= 400) {
      throw ApiException(
        data['message'] ?? 'No se pudo subir la imagen.',
        response.statusCode,
      );
    }
    return data['id'] as String;
  }

  String image(String id) => '$baseUrl/api/images/$id';
  void close() => client.close();
}
