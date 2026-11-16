import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:http/io_client.dart';

import '../cache/json_cache.dart';
import '../media/prepared_upload.dart';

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
  const ApiResponse(this.data, this.headers, [this.status = 200]);

  final int status;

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

/// Rows kept by a previous run. Rows this build cannot read count as no snapshot,
/// so a leftover can never keep a screen from opening.
List<T>? cachedRows<T>(
  ApiResponse? cached,
  T Function(Map<String, dynamic> row) parse,
) {
  if (cached?.data is! List) return null;
  try {
    return [
      for (final row in cached!.data as List)
        parse(Map<String, dynamic>.from(row as Map)),
    ];
  } catch (_) {
    return null;
  }
}

/// Refusals whose cause the API already explains: a support code adds nothing.
const _explainedFailures = {'mail.daily_quota', 'mail.monthly_quota'};

String userMessage(Object error) {
  if (error is TimeoutException) {
    return 'El servidor tardó demasiado en responder. Revisa si la operación se completó antes de reintentar.';
  }
  if (error is UnreadablePhoto) {
    return 'No se pudo leer esta foto. Prueba con otra.';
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
    this.cache,
    this.prepareUpload,
    this.retryReads = false,
    this.readBudget = const Duration(seconds: 150),
    this.requestTimeout = const Duration(seconds: 20),
  }) : client =
           client ??
           IOClient(HttpClient()..idleTimeout = const Duration(seconds: 60));

  final String baseUrl;
  final http.Client client;
  final JsonCache? cache;
  final Future<PreparedUpload> Function(String path, {bool receipt})?
  prepareUpload;
  final bool retryReads;
  final Duration readBudget;
  final Duration requestTimeout;
  final _warmupChanges = StreamController<bool>.broadcast();
  bool _warming = false;
  int _slowRequests = 0;
  bool get warming => _warming;
  Stream<bool> get warmupChanges => _warmupChanges.stream;
  void _setWarming(bool value) {
    if (_closed || _warming == value) return;
    _warming = value;
    _warmupChanges.add(value);
  }

  void Function() _watchServer() {
    var slow = false;
    final timer = Timer(const Duration(seconds: 4), () {
      if (_closed) return;
      slow = true;
      _slowRequests++;
      _setWarming(true);
    });
    return () {
      timer.cancel();
      if (slow) {
        _slowRequests--;
        _setWarming(_slowRequests > 0);
      }
    };
  }

  Future<void>? _waking;
  DateTime? _lastResponse;
  int _cacheGeneration = 0;
  bool _closed = false;
  final _memory = <String, (DateTime, ApiResponse)>{};
  final _sharedReads = <String, Future<ApiResponse>>{};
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

  String _cacheKey(
    String path,
    Map<String, String>? query, {
    String? language,
  }) {
    final entries = (query ?? {}).entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return '$baseUrl|${JsonCache.digest(token ?? "guest")}|${language ?? this.language}|$path|${Uri(queryParameters: Map.fromEntries(entries))}';
  }

  String _snapshotTag(String path) =>
      JsonCache.digest('$baseUrl|${JsonCache.digest(token ?? "guest")}|$path');

  /// Lists a confirmed change made out of date during this run, which reads them
  /// from the API. The disk keeps them for the next start.
  final _outdatedTags = <String>{};

  Future<void> _invalidateAfterMutation(String path) async {
    final resource = path.split('?').first;
    final paths = <String>{};
    var isBlock = false;
    if (resource.startsWith('/me/favorites/')) {
      paths.addAll({'/me/favorites', '/listings'});
    } else if (resource == '/listings' || resource.startsWith('/listings/')) {
      paths.addAll({'/listings', '/me/favorites', '/conversations'});
    } else if (resource.startsWith('/conversations/') ||
        resource.startsWith('/payment-evidences/')) {
      paths.add('/conversations');
      // A deal reserves or sells its listing.
      if (resource.contains('/deal')) {
        paths.addAll({'/listings', '/me/favorites'});
      }
    } else if (resource == '/me/profile' || resource == '/me/terms') {
      paths.add('/auth/me');
    } else if (resource.startsWith('/students/') &&
        resource.endsWith('/block')) {
      paths.addAll({'/listings', '/me/favorites', '/conversations'});
      isBlock = true;
    }
    if (paths.isEmpty) return;
    _cacheGeneration++; // A reading started before the commit cannot repopulate stale data.
    final scope = '$baseUrl|${JsonCache.digest(token ?? "guest")}|';
    _memory.removeWhere(
      (key, _) =>
          key.startsWith(scope) && paths.any((path) => key.contains('|$path|')),
    );
    final tags = paths.map(_snapshotTag).toSet();
    // The next start paints a list and rereads it at once: a moment old beats an
    // empty screen while the server wakes. Someone just blocked must not come
    // back even for that moment, and the profile is saved again after its change.
    if (isBlock || paths.contains('/auth/me')) {
      await cache?.invalidate(tags);
    } else {
      _outdatedTags.addAll(tags);
    }
  }

  bool _snapshotAllowed(String path, Map<String, String>? query) =>
      const {
        '/auth/me',
        '/meta',
        '/listings',
        '/me/favorites',
        '/conversations',
      }.contains(path) &&
      (query?['offset'] == null || query?['offset'] == '0') &&
      // What a student searches for stays out of the disk, and each term would add a file.
      (query?['q'] == null || query!['q']!.isEmpty);

  Future<ApiResponse?> snapshot(
    String path, {
    Map<String, String>? query,
  }) async {
    if (!_snapshotAllowed(path, query)) return null;
    final generation = _cacheGeneration;
    final key = _cacheKey(path, query);
    final memory = _memory[key];
    if (memory != null) return memory.$2;
    if (_outdatedTags.contains(_snapshotTag(path))) return null;
    // Only /meta comes translated, so a language change keeps the other screens.
    final saved =
        await cache?.read(key) ??
        (path == '/meta'
            ? null
            : await cache?.read(
                _cacheKey(
                  path,
                  query,
                  language: language == 'en-US' ? 'es-419' : 'en-US',
                ),
              ));
    if (saved == null ||
        generation != _cacheGeneration ||
        key != _cacheKey(path, query)) {
      return null;
    }
    try {
      return ApiResponse(
        saved['data'],
        Map<String, String>.from(saved['headers'] as Map),
      );
    } catch (_) {
      return null; // A damaged snapshot counts as no snapshot.
    }
  }

  Future<void> saveSnapshot(
    String path,
    dynamic data, {
    Map<String, String>? query,
  }) async {
    if (!_snapshotAllowed(path, query)) return;
    final key = _cacheKey(path, query);
    _memory[key] = (DateTime.now(), ApiResponse(data, const {}));
    await cache?.write(key, {
      'data': data,
      'headers': <String, String>{},
      'tag': _snapshotTag(path),
    });
  }

  Future<void> clearCache() async {
    _cacheGeneration++;
    _memory.clear();
    _sharedReads.clear();
    _outdatedTags.clear();
    await cache?.clear();
  }

  /// Shared metadata is independent of each screen's lifecycle and has a 1h TTL.
  Future<dynamic> metadata() async {
    final key = _cacheKey('/meta', null);
    final existing = _memory[key];
    if (existing != null &&
        DateTime.now().difference(existing.$1) < const Duration(hours: 1)) {
      return existing.$2.data;
    }
    return (await (_sharedReads[key] ??= send('/meta').whenComplete(() {
      _sharedReads.remove(key);
    }))).data;
  }

  Future<void> prewarm() async {
    if (!retryReads || _closed) return;
    try {
      await ensureAwake();
    } catch (_) {
      /* A foreground request can retry. */
    }
  }

  Future<void> ensureAwake() {
    if (!retryReads ||
        (_lastResponse != null &&
            DateTime.now().difference(_lastResponse!) <
                const Duration(minutes: 10))) {
      return Future.value();
    }
    return _waking ??= _wake().whenComplete(() => _waking = null);
  }

  Future<void> _wake() async {
    final stopWatching = _watchServer();
    final clock = Stopwatch()..start();
    try {
      while (!_closed) {
        try {
          final abort = Completer<void>();
          final request = http.AbortableRequest(
            'GET',
            Uri.parse('$baseUrl/actuator/health/liveness'),
            abortTrigger: abort.future,
          );
          final remaining = readBudget - clock.elapsed;
          if (remaining <= Duration.zero) {
            throw TimeoutException('Wake deadline exceeded', readBudget);
          }
          final response = await _receive(
            request,
            abort,
            remaining < requestTimeout ? remaining : requestTimeout,
          );
          if (response.statusCode == 200) {
            _lastResponse = DateTime.now();
            return;
          }
          throw http.ClientException('Server is starting');
        } catch (_) {
          if (clock.elapsed >= readBudget || _closed) rethrow;
          final remaining = readBudget - clock.elapsed;
          await Future<void>.delayed(
            remaining < const Duration(seconds: 1)
                ? remaining
                : const Duration(seconds: 1),
          );
        }
      }
    } finally {
      stopWatching();
    }
  }

  Future<ApiResponse> send(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? query,
    Map<String, String> extraHeaders = const {},
  }) async {
    final reading = method == 'GET' || method == 'HEAD';
    if (!reading) await ensureAwake();
    final clock = Stopwatch()..start();
    final stopWatching = retryReads ? _watchServer() : () {};
    try {
      while (true) {
        try {
          final remaining = readBudget - clock.elapsed;
          if (reading && retryReads && remaining <= Duration.zero) {
            throw TimeoutException('Read deadline exceeded', readBudget);
          }
          return await _sendOnce(
            path,
            method: method,
            body: body,
            query: query,
            extraHeaders: extraHeaders,
            limit: reading && retryReads && remaining < requestTimeout
                ? remaining
                : requestTimeout,
          );
        } catch (error) {
          final transient =
              error is TimeoutException ||
              error is http.ClientException ||
              (error is ApiException &&
                  const [502, 503, 504].contains(error.status));
          if (!reading ||
              !retryReads ||
              !transient ||
              clock.elapsed >= readBudget ||
              _closed) {
            rethrow;
          }
          final remaining = readBudget - clock.elapsed;
          await Future<void>.delayed(
            remaining < const Duration(seconds: 1)
                ? remaining
                : const Duration(seconds: 1),
          );
        }
      }
    } finally {
      stopWatching();
    }
  }

  Future<ApiResponse> _sendOnce(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? query,
    Map<String, String> extraHeaders = const {},
    required Duration limit,
  }) async {
    final generation = _cacheGeneration;
    final requestToken = token;
    final key = _cacheKey(path, query);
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
    request.headers.addAll(extraHeaders);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _receive(request, abort, limit);
    if (response.statusCode < 500) _lastResponse = DateTime.now();
    final data = await _decodeBody(response.body);
    if (response.statusCode >= 400) {
      if (token == requestToken) {
        _signalRefusal(response.statusCode, _code(data));
      }
      throw ApiException(
        _message(data, response.statusCode, 'Solicitud rechazada.'),
        response.statusCode,
        _code(data),
        _retryAfter(response),
        ApiResponse(null, response.headers).header('X-Request-Id'),
      );
    }
    final result = ApiResponse(data, response.headers, response.statusCode);
    if (method != 'GET' &&
        method != 'HEAD' &&
        response.statusCode < 300 &&
        token == requestToken) {
      await _invalidateAfterMutation(path);
    }
    if (method == 'GET' &&
        response.statusCode == 200 &&
        token == requestToken &&
        generation == _cacheGeneration &&
        _snapshotAllowed(path, query)) {
      // The inbox's last_message is private chat content: keep its list metadata only.
      final snapshotData = path == '/conversations' && data is List
          ? data
                .map(
                  (row) =>
                      {...Map<String, dynamic>.from(row as Map)}
                        ..remove('last_message'),
                )
                .toList()
          : data;
      final savedHeaders = <String, String>{
        'x-total-count': ?result.header('X-Total-Count'),
      };
      _memory[key] = (DateTime.now(), ApiResponse(snapshotData, savedHeaders));
      unawaited(
        cache?.write(key, {
              'data': snapshotData,
              'headers': savedHeaders,
              'tag': _snapshotTag(path),
            }) ??
            Future.value(),
      );
    }
    return result;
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
    String? thumbnailPath,
  }) async {
    // Private images travel whole but reduced; only listings add a thumbnail.
    final private =
        path.endsWith('/payment-evidences') || path.endsWith('/photos');
    if (prepareUpload == null || !private) {
      return _uploadFile(
        path,
        filePath,
        fields: fields,
        thumbnailPath: thumbnailPath,
      );
    }
    final prepared = await prepareUpload!(filePath, receipt: true);
    try {
      return await _uploadFile(path, prepared.fullPath, fields: fields);
    } finally {
      await prepared.dispose();
    }
  }

  Future<Map<String, dynamic>> _uploadFile(
    String path,
    String filePath, {
    Map<String, String> fields = const {},
    String? thumbnailPath,
  }) async {
    await ensureAwake();
    final requestToken = token;
    final abort = Completer<void>();
    final request = http.AbortableMultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api$path'),
      abortTrigger: abort.future,
    );
    request.headers.addAll(headers);
    request.fields.addAll(fields);
    request.files.add(await http.MultipartFile.fromPath('file', filePath));
    if (thumbnailPath != null) {
      request.files.add(
        await http.MultipartFile.fromPath('thumb', thumbnailPath),
      );
    }
    final response = await _receive(
      request,
      abort,
      const Duration(seconds: 30),
    );
    final data = await _decodeBody(response.body);
    if (response.statusCode >= 400) {
      if (token == requestToken) {
        _signalRefusal(response.statusCode, _code(data));
      }
      throw ApiException(
        _message(data, response.statusCode, 'No se pudo subir el archivo.'),
        response.statusCode,
        _code(data),
        _retryAfter(response),
        ApiResponse(null, response.headers).header('X-Request-Id'),
      );
    }
    if (token == requestToken) await _invalidateAfterMutation(path);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<String> upload(String filePath, {String? thumbnailPath}) async {
    if (prepareUpload == null) {
      return (await uploadFile(
            '/images',
            filePath,
            thumbnailPath: thumbnailPath,
          ))['id']
          as String;
    }
    final prepared = await prepareUpload!(filePath);
    try {
      return (await _uploadFile(
            '/images',
            prepared.fullPath,
            thumbnailPath: prepared.thumbnailPath,
          ))['id']
          as String;
    } finally {
      await prepared.dispose();
    }
  }

  String image(String id, {bool thumb = false}) {
    const media = String.fromEnvironment('MEDIA_URL');
    if (media.isNotEmpty) {
      return '${media.replaceFirst(RegExp(r"/+$"), "")}/listing/$id/${thumb ? "thumb" : "full"}';
    }
    return '$baseUrl/api/images/$id${thumb ? "?variant=thumb" : ""}';
  }

  /// Full URL for a server path such as /api/payment-evidences/{id}/image.
  String absolute(String path) => '$baseUrl$path';

  void close() {
    _closed = true;
    unawaited(_warmupChanges.close());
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

  static Future<dynamic> _decodeBody(String body) async =>
      body.length < 65536 ? _decode(body) : Isolate.run(() => _decode(body));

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
