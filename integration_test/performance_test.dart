// Physical profile benchmark. Only an isolated .perf package and synthetic local API are supported.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/cache/json_cache.dart';
import 'package:upcx_mobile/core/media/image_preparation.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/features/catalog/catalog_controller.dart';
import 'package:upcx_mobile/features/chats/conversation_controller.dart';

const _fixtureBase = String.fromEnvironment(
  'PERF_FIXTURE_BASE',
  defaultValue: 'http://127.0.0.1:8085',
);
const _apiBase = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8086',
);

Future<Uint8List> _get(Uri uri) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(uri)).close();
    if (response.statusCode != 200) {
      throw HttpException('Fixture HTTP ${response.statusCode}');
    }
    return await consolidateHttpClientResponseBytes(response);
  } finally {
    client.close(force: true);
  }
}

Future<void> _proxy(String state) async {
  await _get(Uri.parse('$_fixtureBase/control?state=$state'));
}

Future<Map<String, Object>> _inspect(String path) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(path);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final bytes = await File(path).readAsBytes();
      var hasExif = false;
      for (var p = 2; p + 4 <= bytes.length;) {
        if (bytes[p] != 255) break;
        final marker = bytes[p + 1];
        if (marker == 218 || marker == 217) break;
        final length = bytes[p + 2] * 256 + bytes[p + 3];
        if (length < 2 || p + length + 2 > bytes.length) break;
        if (marker == 225 &&
            length >= 8 &&
            ascii.decode(bytes.sublist(p + 4, p + 8), allowInvalid: true) ==
                'Exif') {
          hasExif = true;
        }
        p += length + 2;
      }
      return {
        'width': descriptor.width,
        'height': descriptor.height,
        'bytes': bytes.length,
        'exif': hasExif,
      };
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

Future<void> _until(
  WidgetTester tester,
  bool Function() condition,
  Duration timeout,
) async {
  final clock = Stopwatch()..start();
  while (!condition() && clock.elapsed < timeout) {
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(condition(), isTrue);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final report = <String, dynamic>{
    'schema': 1,
    'profile_mode': kProfileMode,
    'synthetic': true,
    'completed': false,
  };
  binding.reportData = report;

  testWidgets(
    'physical compression, HTTP flows and cached interface while proxy sleeps',
    (tester) async {
      expect(
        kProfileMode,
        isTrue,
        reason: 'Run with flutter drive --profile --flavor perf.',
      );
      for (final base in [_fixtureBase, _apiBase]) {
        expect(
          Uri.parse(base).host,
          '127.0.0.1',
          reason: 'This benchmark must never modify shared or production data.',
        );
      }
      final config = jsonDecode(
        utf8.decode(await _get(Uri.parse('$_fixtureBase/config.json'))),
      ) as Map<String, dynamic>;
      final sources = (config['fixtureUrls'] as List).cast<String>();
      expect(sources.length, 5);
      await _proxy('awake');
      final cache = JsonCache(directory: getApplicationCacheDirectory);
      await cache.clear();
      final tokens = SecureTokenStore();
      await tokens.delete(); // .perf package storage is separate from QA and production.
      final api = UpcxApi(
        baseUrl: _apiBase,
        cache: cache,
        retryReads: true,
        prepareUpload: prepareImage,
      );
      final session = SessionController(api: api, tokens: tokens);
      final signInClock = Stopwatch()..start();
      await session.signIn(
        config['email'] as String,
        config['password'] as String,
      );
      report['login_client_ms'] = signInClock.elapsedMilliseconds;

      final scratch = await (await getTemporaryDirectory()).createTemp(
        'upcx-physical-fixtures-',
      );
      final preparations = <Map<String, dynamic>>[];
      report['photos'] = preparations;
      try {
        final downloadClock = Stopwatch()..start();
        for (var index = 0; index < sources.length; index++) {
          final url = Uri.parse(_fixtureBase).resolve(sources[index]);
          await File('${scratch.path}/source-$index.jpg')
              .writeAsBytes(await _get(url));
        }
        report['fixture_download_ms'] = downloadClock.elapsedMilliseconds;
        final batch = Stopwatch()..start();
        for (var offset = 0; offset < sources.length; offset += 2) {
          await Future.wait(
            List.generate(min(2, sources.length - offset), (position) async {
              final index = offset + position;
              final source = File('${scratch.path}/source-$index.jpg');
              final clock = Stopwatch()..start();
              final prepared = await prepareImage(source.path);
              final preparationMs = clock.elapsedMilliseconds;
              try {
                final full = await _inspect(prepared.fullPath);
                final thumb = await _inspect(prepared.thumbnailPath!);
                final sample = <String, dynamic>{
                  'index': index,
                  'input_bytes': await source.length(),
                  'prepare_ms': preparationMs,
                  'full': full,
                  'thumb': thumb,
                };
                preparations.add(sample);
                for (final (image, edge) in [(full, 1600), (thumb, 480)]) {
                  expect(
                    max(image['width'] as int, image['height'] as int),
                    lessThanOrEqualTo(edge),
                  );
                  expect(image['exif'], false);
                }
                if (sources[index].toLowerCase().contains('orientation6')) {
                  expect(
                    full['height'] as int,
                    greaterThan(full['width'] as int),
                    reason: 'Orientation6 fixture is landscape pixels; output must be physically portrait.',
                  );
                }
                final uploadClock = Stopwatch()..start();
                await api.uploadFile(
                  '/images',
                  prepared.fullPath,
                  thumbnailPath: prepared.thumbnailPath,
                );
                sample['upload_ms'] = uploadClock.elapsedMilliseconds;
              } finally {
                await prepared.dispose();
              }
            }),
          );
        }
        report['five_photo_batch_ms'] = batch.elapsedMilliseconds;
        preparations.sort(
          (a, b) => (a['index'] as int).compareTo(b['index'] as int),
        );
        report['photos'] = preparations;
        final receiptClock = Stopwatch()..start();
        final receipt = await prepareImage(
          '${scratch.path}/source-0.jpg',
          receipt: true,
        );
        try {
          final image = await _inspect(receipt.fullPath);
          report['receipt'] = {
            ...image,
            'prepare_ms': receiptClock.elapsedMilliseconds,
          };
          expect(
            max(image['width'] as int, image['height'] as int),
            lessThanOrEqualTo(2000),
          );
          expect(image['exif'], false);
        } finally {
          await receipt.dispose();
        }

        final catalog = CatalogController(api: api);
        final catalogClock = Stopwatch()..start();
        await catalog.load();
        report['catalog_network_ms'] = catalogClock.elapsedMilliseconds;
        expect(catalog.error, isNull);
        expect(catalog.items, isNotEmpty);
        final title = catalog.items.first.title;
        // Read waits for the cache write queue, so the next API really starts from disk.
        expect(
          await api.snapshot(
            '/listings',
            query: catalog.filters.toQuery(limit: 20, offset: 0),
          ),
          isNotNull,
        );
        final conversation = ConversationController(
          api: api,
          conversationId: config['conversationId'] as String,
          myId: session.me!.id,
        );
        await conversation.load();
        expect(conversation.error, isNull);
        final sendClock = Stopwatch()..start();
        final send = conversation.send(
          'Synthetic physical performance message',
        );
        report['optimistic_message_visible_ms'] = sendClock.elapsedMilliseconds;
        expect(
          conversation.detail!.messages.any(
            (message) => message.id.startsWith('pending:'),
          ),
          isTrue,
        );
        expect(await send, isNull);
        report['message_ack_ms'] = sendClock.elapsedMilliseconds;
        for (var poll = 0; poll < 4; poll++) {
          await conversation.refresh();
        }
        expect(conversation.pollInterval.inSeconds, greaterThanOrEqualTo(15));
        report['poll_interval_seconds'] = conversation.pollInterval.inSeconds;
        conversation.dispose();
        catalog.dispose();
        session.dispose();
        api.close();

        await _proxy('sleep');
        final restored = UpcxApi(
          baseUrl: _apiBase,
          cache: JsonCache(directory: getApplicationCacheDirectory),
          retryReads: true,
          prepareUpload: prepareImage,
        );
        final paintClock = Stopwatch()..start();
        await tester.pumpWidget(
          UpcxApp(api: restored, tokens: SecureTokenStore()),
        );
        await _until(
          tester,
          () => find.text(title).evaluate().isNotEmpty,
          const Duration(seconds: 10),
        );
        report['cached_catalog_render_ms'] = paintClock.elapsedMilliseconds;
        report['cached_render_under_1s'] =
            paintClock.elapsedMilliseconds < 1000;
        report['network_unavailable_kind'] = 'local proxy HTTP503 simulation, not airplane mode or real Render sleep';
        await _until(
          tester,
          () => find
              .textContaining('Despertando el servidor')
              .evaluate()
              .isNotEmpty,
          const Duration(seconds: 8),
        );
        report['wake_banner_observed_ms'] = paintClock.elapsedMilliseconds;
        await _proxy('awake');
        await _until(
          tester,
          () =>
              find.textContaining('Despertando el servidor').evaluate().isEmpty,
          const Duration(seconds: 30),
        );
        await tester.pumpWidget(const SizedBox());
        report['completed'] = true;
        // Only aggregate metrics; never account details, tokens or student content.
        debugPrint('UPCX_PHYSICAL_METRICS ${jsonEncode(report)}');
      } finally {
        await _proxy('awake');
        await scratch.delete(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
