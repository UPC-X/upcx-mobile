import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/cache/json_cache.dart';
import 'package:upcx_mobile/core/media/prepared_upload.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/saved_controller.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/features/catalog/catalog_controller.dart';
import 'package:upcx_mobile/features/catalog/catalog_filters.dart';
import 'package:upcx_mobile/features/chats/conversation_controller.dart';
import 'package:upcx_mobile/features/chats/inbox_controller.dart';
import 'package:upcx_mobile/features/publish/listing_repository.dart';
import 'package:upcx_mobile/features/publish/publish_draft.dart';

import '../support/chat_fixtures.dart';
import '../support/fixtures.dart';

void main() {
  test('an old restore refusal cannot sign out a newer login', () async {
    final reading = Completer<http.Response>();
    final started = Completer<void>();
    final replacement = {...profileJson, 'name': 'New session'};
    final api = UpcxApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/me')) {
          started.complete();
          return reading.future;
        }
        return jsonResponse({'token': 'new-session', 'student': replacement});
      }),
    );
    final tokens = MemoryTokenStore();
    await tokens.write('old-session');
    final session = SessionController(api: api, tokens: tokens);
    addTearDown(session.dispose);
    addTearDown(api.close);
    final restoring = session.restore();
    await started.future;
    await session.signIn('synthetic@upc.edu.pe', 'synthetic-password');
    reading.complete(jsonResponse({'message': 'Old session expired'}, 401));
    await restoring;
    expect(session.status, SessionStatus.signedIn);
    expect(session.me!.name, 'New session');
    expect(api.token, 'new-session');
    expect(await tokens.read(), 'new-session');
  });

  test('a confirmed favorite change hides lists from this run and keeps them for the next start', () async {
    final directory = await Directory.systemTemp.createTemp(
      'upcx-invalidate-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final cache = JsonCache(directory: () async => directory);
    final api = UpcxApi(
      cache: cache,
      client: MockClient((_) async => jsonResponse({})),
    )..token = 'same-session';
    addTearDown(api.close);
    await api.saveSnapshot('/auth/me', profileJson);
    await api.saveSnapshot('/me/favorites', [listingJson('one')]);
    await api.saveSnapshot('/listings', [listingJson('one')]);
    await api.call('/me/favorites/one', method: 'DELETE');
    expect(await api.snapshot('/me/favorites'), isNull);
    expect(await api.snapshot('/listings'), isNull);
    final reopened = UpcxApi(cache: cache)..token = 'same-session';
    addTearDown(reopened.close);
    expect(await reopened.snapshot('/me/favorites'), isNotNull);
    expect(await reopened.snapshot('/listings'), isNotNull);
    expect((await reopened.snapshot('/auth/me'))!.data, profileJson);
    reopened.token = 'different-session';
    expect(await reopened.snapshot('/listings'), isNull);
    expect(await reopened.snapshot('/auth/me'), isNull);
  });

  test('blocking someone removes the lists from disk at once', () async {
    final directory = await Directory.systemTemp.createTemp('upcx-block-test-');
    addTearDown(() => directory.delete(recursive: true));
    final cache = JsonCache(directory: () async => directory);
    final api = UpcxApi(
      cache: cache,
      client: MockClient((_) async => jsonResponse({})),
    )..token = 'same-session';
    addTearDown(api.close);
    await api.saveSnapshot('/auth/me', profileJson);
    await api.saveSnapshot('/me/favorites', [listingJson('one')]);
    await api.saveSnapshot('/listings', [listingJson('one')]);
    await api.saveSnapshot('/conversations', [
      {'id': 'c1'},
    ]);
    await api.setBlocked('student-2', blocked: true);
    final reopened = UpcxApi(cache: cache)..token = 'same-session';
    addTearDown(reopened.close);
    expect(await reopened.snapshot('/me/favorites'), isNull);
    expect(await reopened.snapshot('/listings'), isNull);
    expect(await reopened.snapshot('/conversations'), isNull);
    expect(await reopened.snapshot('/auth/me'), isNotNull);
  });

  test(
    'the catalog opens with content when a favorite change ended the last run',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'upcx-reopen-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final cache = JsonCache(directory: () async => directory);
      final api = UpcxApi(
        cache: cache,
        client: MockClient((_) async => jsonResponse({})),
      )..token = 'same-session';
      addTearDown(api.close);
      await api.saveSnapshot('/listings', [
        listingJson('one'),
      ], query: const CatalogFilters().toQuery(limit: 20, offset: 0));
      await api.call('/me/favorites/one', method: 'PUT');
      final asleep = Completer<http.Response>();
      final reopened = UpcxApi(
        cache: cache,
        client: MockClient(
          (request) => request.url.path.endsWith('/meta')
              ? Future.value(jsonResponse(metaJson))
              : asleep.future,
        ),
      )..token = 'same-session';
      addTearDown(reopened.close);
      final catalog = CatalogController(api: reopened);
      addTearDown(catalog.dispose);
      final painted = Completer<void>();
      catalog.addListener(() {
        if (catalog.items.isNotEmpty && !painted.isCompleted) {
          painted.complete();
        }
      });
      final loading = catalog.load();
      await painted.future.timeout(const Duration(seconds: 5));
      expect(catalog.items.single.id, 'one');
      asleep.complete(jsonResponse([listingJson('fresh')]));
      await loading;
      expect(catalog.items.single.id, 'fresh');
    },
  );

  test('a profile change leaves no older copy in the other language', () async {
    final directory = await Directory.systemTemp.createTemp(
      'upcx-profile-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final api = UpcxApi(
      cache: JsonCache(directory: () async => directory),
      client: MockClient((_) async => jsonResponse(profileJson)),
    )..token = 'same-session';
    addTearDown(api.close);
    await api.saveSnapshot('/auth/me', profileJson);
    api.language = 'en-US';
    await api.call('/me/terms', method: 'POST');
    api.language = 'es-419';
    expect(await api.snapshot('/auth/me'), isNull);
  });

  test(
    'a language change keeps every snapshot except the translated options',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'upcx-language-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final cache = JsonCache(directory: () async => directory);
      final api = UpcxApi(cache: cache)..token = 'same-session';
      addTearDown(api.close);
      await api.saveSnapshot('/auth/me', profileJson);
      await api.saveSnapshot('/listings', [listingJson('one')], query: page);
      await api.saveSnapshot('/meta', {'categories': <String>[]});
      final reopened = UpcxApi(cache: cache)
        ..token = 'same-session'
        ..language = 'en-US';
      addTearDown(reopened.close);
      expect((await reopened.snapshot('/auth/me'))!.data, profileJson);
      expect(await reopened.snapshot('/listings', query: page), isNotNull);
      expect(await reopened.snapshot('/meta'), isNull);
    },
  );

  test('closing the session forgets which lists were out of date', () async {
    final api = UpcxApi(
      cache: JsonCache(
        directory: () async {
          final directory = await Directory.systemTemp.createTemp(
            'upcx-outdated-test-',
          );
          addTearDown(() => directory.delete(recursive: true));
          return directory;
        },
      ),
      client: MockClient((_) async => jsonResponse({})),
    )..token = 'same-session';
    addTearDown(api.close);
    await api.call('/me/favorites/one', method: 'DELETE');
    await api.clearCache();
    await api.saveSnapshot('/listings', [listingJson('one')]);
    expect(await api.snapshot('/listings'), isNotNull);
  });

  test(
    'a GET begun before a confirmed mutation cannot recreate its old snapshot',
    () async {
      final reading = Completer<http.Response>();
      final api = UpcxApi(
        client: MockClient(
          (request) async =>
              request.method == 'GET' ? reading.future : jsonResponse({}),
        ),
      )..token = 'same-session';
      addTearDown(api.close);
      final pending = api.send('/me/favorites');
      await api.call('/me/favorites/one', method: 'DELETE');
      reading.complete(jsonResponse([listingJson('one')]));
      await pending;
      expect(await api.snapshot('/me/favorites'), isNull);
    },
  );

  test(
    'first favorite load cannot overwrite a newer confirmed removal',
    () async {
      final reading = Completer<http.Response>();
      final started = Completer<void>();
      final api = UpcxApi(
        client: MockClient((request) async {
          if (request.method == 'GET') {
            started.complete();
            return reading.future;
          }
          return jsonResponse({});
        }),
      );
      addTearDown(api.close);
      await api.saveSnapshot(
        '/me/favorites',
        [listingJson('one')],
        query: {'limit': '20', 'offset': '0'},
      );
      final saved = SavedController(api);
      addTearDown(saved.dispose);
      final loading = saved.load();
      await started.future;
      expect(saved.items.single.id, 'one');
      expect(await saved.remove(saved.items.single), isNull);
      reading.complete(jsonResponse([listingJson('one')]));
      await loading;
      expect(saved.items, isEmpty);
      expect(saved.isSaved('one'), isFalse);
    },
  );

  test('first favorite load keeps an optimistic removal while its write is pending', () async {
    final reading = Completer<http.Response>();
    final writing = Completer<http.Response>();
    final started = Completer<void>();
    final api = UpcxApi(
      client: MockClient((request) async {
        if (request.method == 'GET') {
          started.complete();
          return reading.future;
        }
        return writing.future;
      }),
    );
    addTearDown(api.close);
    await api.saveSnapshot(
      '/me/favorites',
      [listingJson('one')],
      query: {'limit': '20', 'offset': '0'},
    );
    final saved = SavedController(api);
    addTearDown(saved.dispose);
    final loading = saved.load();
    await started.future;
    final removing = saved.remove(Listing.fromJson(listingJson('one')));
    reading.complete(jsonResponse([listingJson('one')]));
    await loading;
    expect(saved.items, isEmpty);
    expect(saved.isSaved('one'), isFalse);
    writing.complete(jsonResponse({}));
    expect(await removing, isNull);
  });

  test(
    'a transient read retries, and a write wakes once without retrying',
    () async {
      var reads = 0;
      var writes = 0;
      var wakeups = 0;
      final api = UpcxApi(
        retryReads: true,
        readBudget: const Duration(seconds: 2),
        client: MockClient((request) async {
          if (request.url.path == '/actuator/health/liveness') {
            wakeups++;
            return jsonResponse({'status': 'UP'});
          }
          if (request.method == 'POST') {
            writes++;
            return jsonResponse({'message': 'Refused'}, 503);
          }
          reads++;
          return reads == 1 ? http.Response('', 502) : jsonResponse([]);
        }),
      );
      addTearDown(api.close);
      await expectLater(
        api.call('/support', method: 'POST'),
        throwsA(isA<ApiException>()),
      );
      expect(wakeups, 1);
      expect(writes, 1);
      expect(await api.call('/listings'), isEmpty);
      expect(reads, 2);
    },
  );

  test(
    'disk snapshots isolate sessions and exclude chat message content',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'upcx-cache-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final cache = JsonCache(directory: () async => directory);
      final api = UpcxApi(
        cache: cache,
        client: MockClient(
          (_) async => jsonResponse([
            {
              'id': 'c1',
              'last_message': 'PRIVATE MESSAGE',
              'title': 'Synthetic listing',
            },
          ]),
        ),
      )..token = 'token-a';
      addTearDown(api.close);
      await api.send('/conversations');
      final snapshot = await api.snapshot('/conversations');
      expect((snapshot!.data as List).single, isNot(contains('last_message')));
      api.token = 'token-b';
      expect(await api.snapshot('/conversations'), isNull);
      api.token = 'token-a';
      expect(await api.snapshot('/conversations/c1/messages'), isNull);
      final files = await directory
          .list(recursive: true)
          .where((e) => e is File)
          .cast<File>()
          .toList();
      expect(files, isNotEmpty);
      expect(
        await files.single.readAsString(),
        isNot(contains('PRIVATE MESSAGE')),
      );
      expect(await files.single.readAsString(), isNot(contains('token-a')));
      await api.clearCache();
      expect(await api.snapshot('/conversations'), isNull);
    },
  );

  test(
    'cached profile opens immediately, then a fresh 401 clears the session',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'upcx-session-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final cache = JsonCache(directory: () async => directory);
      final seed = UpcxApi(cache: cache)..token = 'abc';
      await seed.saveSnapshot('/auth/me', profileJson);
      seed.close();
      final fresh = Completer<http.Response>();
      final api = UpcxApi(
        cache: cache,
        client: MockClient((_) => fresh.future),
      );
      final tokens = MemoryTokenStore();
      await tokens.write('abc');
      final session = SessionController(api: api, tokens: tokens);
      addTearDown(session.dispose);
      addTearDown(api.close);
      await session.restore();
      expect(session.status, SessionStatus.signedIn);
      expect(session.me!.name, profileJson['name']);
      expect(fresh.isCompleted, isFalse);
      fresh.complete(jsonResponse({'message': 'Expired'}, 401));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(session.status, SessionStatus.signedOut);
      expect(await tokens.read(), isNull);
      expect(await api.snapshot('/auth/me'), isNull);
    },
  );

  test('additive login profile avoids a second HTTP request', () async {
    final paths = <String>[];
    final api = UpcxApi(
      client: MockClient((request) async {
        paths.add(request.url.path);
        return jsonResponse({'token': 'abc', 'student': profileJson});
      }),
    );
    final session = SessionController(api: api, tokens: MemoryTokenStore());
    addTearDown(session.dispose);
    addTearDown(api.close);
    await session.signIn('synthetic@upc.edu.pe', 'synthetic-password');
    expect(paths, ['/api/auth/login']);
    expect(session.me!.name, profileJson['name']);
  });

  test(
    'unchanged conversation uses ETag and does not request messages',
    () async {
      final paths = <String>[];
      final api = UpcxApi(
        client: MockClient((request) async {
          paths.add(request.url.path);
          if (request.headers['If-None-Match'] == '"v1"') {
            return http.Response('', 304);
          }
          return http.Response(
            jsonEncode(conversationJson()),
            200,
            headers: {'ETag': '"v1"'},
          );
        }),
      );
      final controller = ConversationController(
        api: api,
        conversationId: 'conv-1',
        myId: 'buyer-1',
      );
      addTearDown(controller.dispose);
      addTearDown(api.close);
      await controller.load();
      final previous = controller.detail;
      await controller.refresh();
      expect(controller.detail, same(previous));
      expect(paths, ['/api/conversations/conv-1', '/api/conversations/conv-1']);
    },
  );

  test(
    'message is visible before the server replies and rolls back a refusal',
    () async {
      final posted = Completer<http.Response>();
      final api = UpcxApi(
        client: MockClient((request) async {
          if (request.method == 'POST') return posted.future;
          return jsonResponse(conversationJson());
        }),
      );
      final controller = ConversationController(
        api: api,
        conversationId: 'conv-1',
        myId: 'buyer-1',
      );
      addTearDown(controller.dispose);
      addTearDown(api.close);
      await controller.load();
      final sending = controller.send('Synthetic hello');
      expect(controller.detail!.messages.last.content, 'Synthetic hello');
      expect(controller.detail!.messages.last.id, startsWith('pending:'));
      posted.complete(jsonResponse({'message': 'Refused'}, 403));
      expect(await sending, 'Refused');
      expect(controller.detail!.messages, isEmpty);
    },
  );

  test(
    'selected photo uploads share tasks, stay at two and reuse saved IDs',
    () async {
      final api = _UploadApi();
      addTearDown(api.close);
      final repository = ListingRepository(api);
      final photos = List.generate(
        5,
        (i) => PhotoSlot.local('synthetic-$i.jpg'),
      );
      final tasks = photos.map(repository.uploadPhoto).toList();
      final duplicate = repository.uploadPhoto(photos.first);
      expect(api.requests.length, 2);
      for (var i = 0; i < 5; i++) {
        api.requests[i].complete('image-$i');
        await Future<void>.delayed(Duration.zero);
        expect(api.active, lessThanOrEqualTo(2));
      }
      expect(await Future.wait(tasks), [
        'image-0',
        'image-1',
        'image-2',
        'image-3',
        'image-4',
      ]);
      expect(await duplicate, 'image-0');
      expect(await repository.uploadPhoto(photos.first), 'image-0');
      expect(api.requests.length, 5);
      expect(api.maximumActive, 2);
    },
  );

  test(
    'a polled confirmation survives retry after a lost message response',
    () async {
      var posts = 0;
      String? clientId;
      final api = UpcxApi(
        client: MockClient((request) async {
          if (request.method == 'POST') {
            posts++;
            clientId = (jsonDecode(request.body) as Map)['clientId'] as String;
            return jsonResponse({'message': 'Response lost'}, 504);
          }
          final rows = clientId == null
              ? <Map<String, dynamic>>[]
              : [
                  messageJson(
                    'stored',
                    sender: 'buyer-1',
                    content: 'Synthetic hello',
                  )..['client_id'] = clientId,
                ];
          if (request.url.path.endsWith('/messages')) return jsonResponse(rows);
          return jsonResponse(conversationJson(messages: rows));
        }),
      );
      final controller = ConversationController(
        api: api,
        conversationId: 'conv-1',
        myId: 'buyer-1',
      );
      addTearDown(controller.dispose);
      addTearDown(api.close);
      await controller.load();
      expect(await controller.send('Synthetic hello'), 'Response lost');
      await controller.refresh();
      expect(controller.detail!.messages.single.id, 'stored');
      expect(await controller.send('Synthetic hello'), isNull);
      expect(controller.detail!.messages.single.id, 'stored');
      expect(posts, 1);
    },
  );

  group('snapshots a previous run left behind', () {
    late Directory directory;
    late JsonCache cache;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('upcx-damaged-');
      cache = JsonCache(directory: () async => directory);
    });
    tearDown(() async {
      // A read waits for the writes the requests left queued.
      await cache.read('settled');
      await directory.delete(recursive: true);
    });

    UpcxApi damaged(http.Response Function(http.Request) answer) => UpcxApi(
      cache: cache,
      client: MockClient((request) async => answer(request)),
    )..token = 'synthetic-session';

    Future<void> leave(UpcxApi api, String path, Object data) =>
        api.saveSnapshot(path, data, query: path == '/auth/me' ? null : page);

    test('an unreadable profile does not leave the session unknown', () async {
      final api = damaged((_) => jsonResponse(profileJson));
      addTearDown(api.close);
      await leave(api, '/auth/me', {'id': 12, 'name': false});
      final tokens = MemoryTokenStore();
      await tokens.write('synthetic-session');
      final session = SessionController(api: api, tokens: tokens);
      addTearDown(session.dispose);
      await session.restore();
      expect(session.status, SessionStatus.signedIn);
      expect(session.me!.id, profileJson['id']);
    });

    test('unreadable rows do not leave the catalog loading', () async {
      final api = damaged(
        (request) => request.url.path.endsWith('/meta')
            ? jsonResponse(metaJson)
            : jsonResponse([listingJson('fresh')]),
      );
      addTearDown(api.close);
      await api.saveSnapshot('/listings', [
        {'id': 12},
      ], query: const CatalogFilters().toQuery(limit: 20, offset: 0));
      final catalog = CatalogController(api: api);
      addTearDown(catalog.dispose);
      await catalog.load();
      expect(catalog.loading, isFalse);
      expect(catalog.items.single.id, 'fresh');
    });

    test(
      'unreadable rows do not leave the inbox or favorites loading',
      () async {
        final api = damaged(
          (request) => request.url.path.endsWith('/me/summary')
              ? jsonResponse({'unread_conversations': 0})
              : jsonResponse(const <Object>[]),
        );
        addTearDown(api.close);
        await leave(api, '/conversations', [
          {'id': 12},
        ]);
        await leave(api, '/me/favorites', [
          {'id': 12},
        ]);
        final inbox = InboxController(api, summary: SummaryController(api));
        addTearDown(inbox.dispose);
        await inbox.load();
        expect(inbox.loading, isFalse);
        expect(inbox.items, isEmpty);
        final saved = SavedController(api);
        addTearDown(saved.dispose);
        await saved.load();
        expect(saved.loading, isFalse);
        expect(saved.items, isEmpty);
      },
    );
  });

  test('a photo that cannot be read is not blamed on the connection', () {
    expect(
      userMessage(const UnreadablePhoto()),
      'No se pudo leer esta foto. Prueba con otra.',
    );
  });

  test('searches stay off the disk and old snapshots leave room', () async {
    final directory = await Directory.systemTemp.createTemp('upcx-prune-');
    addTearDown(() => directory.delete(recursive: true));
    final cache = JsonCache(directory: () async => directory);
    final api = UpcxApi(cache: cache)..token = 'synthetic-session';
    addTearDown(api.close);
    await api.saveSnapshot(
      '/listings',
      const <Object>[],
      query: {'q': 'synthetic term', 'offset': '0'},
    );
    final snapshots = Directory('${directory.path}/upcx-snapshots');
    expect(await snapshots.exists(), isFalse);
    for (var i = 0; i < JsonCache.maxSnapshots + 3; i++) {
      await cache.write('synthetic-$i', {'value': i});
    }
    expect(
      await snapshots
          .list()
          .where((entry) => entry.path.endsWith('.json'))
          .length,
      JsonCache.maxSnapshots,
    );
    expect(await cache.read('synthetic-${JsonCache.maxSnapshots + 2}'), {
      'value': JsonCache.maxSnapshots + 2,
    });
  });

  test('a failed filter does not show the rows of the previous one', () async {
    var fail = false;
    final api = UpcxApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/meta')) return jsonResponse(metaJson);
        if (fail) return jsonResponse({'message': 'Refused'}, 400);
        return jsonResponse([listingJson('previous')]);
      }),
    );
    addTearDown(api.close);
    final catalog = CatalogController(api: api);
    addTearDown(catalog.dispose);
    await catalog.load();
    fail = true;
    await catalog.refresh();
    expect(catalog.items.single.id, 'previous');
    await catalog.applyFilters(const CatalogFilters(campus: 'Monterrico'));
    expect(catalog.items, isEmpty);
    expect(catalog.error, 'Refused');
  });

  test('the unread filter replaces a reading still in flight', () async {
    final queries = <String, Completer<http.Response>>{};
    final api = UpcxApi(
      client: MockClient((request) {
        if (request.url.path.endsWith('/me/summary')) {
          return Future.value(jsonResponse({'unread_conversations': 1}));
        }
        final key = request.url.queryParameters['unread'] ?? 'all';
        return (queries[key] = Completer<http.Response>()).future;
      }),
    );
    addTearDown(api.close);
    final inbox = InboxController(api, summary: SummaryController(api));
    addTearDown(inbox.dispose);
    final everything = inbox.load();
    await Future<void>.delayed(Duration.zero);
    final unread = inbox.setUnreadOnly(true);
    await Future<void>.delayed(Duration.zero);
    expect(queries.keys, containsAll(['all', 'true']));
    queries['all']!.complete(jsonResponse([summaryJson('old-filter')]));
    await everything;
    expect(inbox.loading, isTrue, reason: 'the reading that counts is pending');
    queries['true']!.complete(jsonResponse([summaryJson('unread')]));
    await unread;
    expect(inbox.loading, isFalse);
    expect(inbox.items.single.id, 'unread');
  });

  test('a poll that could not read the messages does not hide them', () async {
    var failMessages = false;
    final rows = <Map<String, dynamic>>[];
    var ifNoneMatch = <String?>[];
    final api = UpcxApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/read')) return jsonResponse({});
        if (request.url.path.endsWith('/messages')) {
          if (failMessages) return jsonResponse({'message': 'Down'}, 400);
          return jsonResponse(rows);
        }
        final seen = request.headers['If-None-Match'];
        ifNoneMatch.add(seen);
        if (seen == '"v2"') return http.Response('', 304);
        return http.Response(
          jsonEncode(conversationJson(messages: rows)),
          200,
          headers: {
            'content-type': 'application/json',
            'etag': rows.isEmpty ? '"v1"' : '"v2"',
          },
        );
      }),
    );
    addTearDown(api.close);
    final controller = ConversationController(
      api: api,
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );
    addTearDown(controller.dispose);
    await controller.load();
    rows.add(messageJson('incoming', sender: 'seller-1', content: 'Hello'));
    failMessages = true;
    await controller.refresh();
    expect(controller.detail!.messages, isEmpty);
    failMessages = false;
    ifNoneMatch = [];
    await controller.refresh();
    expect(ifNoneMatch.single, '"v1"');
    expect(controller.detail!.messages.single.id, 'incoming');
  });

  test('a poll failure does not stop the message waiting for it', () async {
    final reading = Completer<http.Response>();
    var polled = false;
    var posts = 0;
    final api = UpcxApi(
      client: MockClient((request) async {
        if (request.method == 'POST') {
          posts++;
          return jsonResponse(
            messageJson('stored', sender: 'buyer-1', content: 'Hello'),
          );
        }
        if (!polled) {
          polled = true;
          return jsonResponse(conversationJson());
        }
        return reading.future;
      }),
    );
    addTearDown(api.close);
    final controller = ConversationController(
      api: api,
      conversationId: 'conv-1',
      myId: 'buyer-1',
    );
    addTearDown(controller.dispose);
    await controller.load();
    final poll = controller.refresh();
    await Future<void>.delayed(Duration.zero);
    final sending = controller.send('Hello');
    reading.complete(jsonResponse({'message': 'Busy'}, 400));
    await poll;
    expect(await sending, isNull);
    expect(posts, 1);
  });

  test('a deal step evicts the lists its listing appears in', () async {
    final directory = await Directory.systemTemp.createTemp('upcx-deal-');
    addTearDown(() => directory.delete(recursive: true));
    final api = UpcxApi(
      cache: JsonCache(directory: () async => directory),
      client: MockClient((_) async => jsonResponse(conversationJson())),
    )..token = 'synthetic-session';
    addTearDown(api.close);
    await api.saveSnapshot('/listings', [listingJson('reserved')], query: page);
    await api.call('/conversations/conv-1/deal/accept', method: 'POST');
    expect(await api.snapshot('/listings', query: page), isNull);
    await api.saveSnapshot('/listings', [listingJson('reserved')], query: page);
    await api.call('/conversations/conv-1/messages', method: 'POST');
    expect(await api.snapshot('/listings', query: page), isNotNull);
  });
}

const page = {'limit': '20', 'offset': '0'};

class _UploadApi extends UpcxApi {
  final requests = <Completer<String>>[];
  int active = 0;
  int maximumActive = 0;
  @override
  Future<String> upload(String filePath, {String? thumbnailPath}) async {
    active++;
    if (active > maximumActive) maximumActive = active;
    final result = Completer<String>();
    requests.add(result);
    try {
      return await result.future;
    } finally {
      active--;
    }
  }
}
