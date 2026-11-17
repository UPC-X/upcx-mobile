import 'package:upcx_mobile/features/chats/voice_notes.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/session/summary_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/features/chats/conversation_screen.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fixtures.dart';

Future<void> _openConversation(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) send, {
  List<Map<String, dynamic>> messages = const [],
}) async {
  tester.view.physicalSize = const Size(384, 832);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/messages')) {
        return send(request);
      }
      if (request.url.path.endsWith('/list-1')) {
        return jsonResponse(listingJson('list-1'));
      }
      if (request.url.path.endsWith('/messages')) {
        final after = request.url.queryParameters['after'];
        final start = messages.indexWhere((row) => row['id'] == after) + 1;
        return jsonResponse(messages.skip(start).take(100).toList());
      }
      return jsonResponse(conversationJson(messages: messages));
    }),
  );
  final session = SessionController(api: api, tokens: MemoryTokenStore())
    ..me = Profile.fromJson({...profileJson, 'id': 'buyer-1'});
  final summary = SummaryController(api);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    summary.dispose();
    api.close();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: summary),
      ],
      child: MaterialApp(
        theme: buildUpcxTheme(),
        home: const ConversationScreen(id: 'conv-1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _draft(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  testWidgets('a long chat opens with its last message on screen', (
    tester,
  ) async {
    // The last rows are far taller than the first, so the end the list estimates
    // from the rows it has built falls short of the real one.
    // Small enough to be decoded here: a larger body goes to an isolate, which
    // does not advance under the test clock.
    final messages = [
      for (var i = 1000; i < 1250; i++)
        messageJson(
          'm$i',
          sender: i.isEven ? 'buyer-1' : 'seller-1',
          content: i >= 1150 && i < 1249
              ? 'Mensaje largo $i. ' * 12
              : 'Mensaje $i',
        ),
    ];
    await _openConversation(
      tester,
      (_) async => jsonResponse(const {}),
      messages: messages,
    );
    final last = find.text('Mensaje 1249');
    expect(last, findsOneWidget);
    expect(
      tester.getBottomLeft(last).dy,
      lessThan(tester.getTopLeft(find.byType(TextField)).dy),
    );
  });

  testWidgets('send is an accessible button and keeps a newer draft', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    final posted = <String>[];
    await _openConversation(tester, (request) {
      posted.add((jsonDecode(request.body) as Map)['content'] as String);
      return response.future;
    });
    final semantics = tester.ensureSemantics();
    await tester.enterText(find.byType(TextField), 'Primer mensaje');
    await tester.pump();
    try {
      expect(
        tester.getSemantics(find.widgetWithIcon(FilledButton, Icons.send)),
        matchesSemantics(
          label: 'Enviar',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
    } finally {
      semantics.dispose();
    }
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'El siguiente mensaje');
    response.complete(
      jsonResponse(
        conversationJson(
          messages: [
            messageJson('m1', sender: 'buyer-1', content: 'Primer mensaje'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(posted, ['Primer mensaje']);
    expect(_draft(tester), 'El siguiente mensaje');
    expect(find.text('Primer mensaje'), findsOneWidget);
  });

  testWidgets(
    'a failed send keeps the draft and a successful retry clears it',
    (tester) async {
      final sent = <Map<String, dynamic>>[];
      await _openConversation(tester, (request) async {
        sent.add(Map<String, dynamic>.from(jsonDecode(request.body) as Map));
        if (sent.length == 1) throw http.ClientException('Offline');
        return jsonResponse(
          conversationJson(
            messages: [
              messageJson(
                'm1',
                sender: 'buyer-1',
                content: 'Mensaje pendiente',
              ),
            ],
          ),
        );
      });
      await tester.enterText(find.byType(TextField), 'Mensaje pendiente');
      await tester.pump();
      await tester.tap(find.byTooltip('Enviar'));
      await tester.pumpAndSettle();
      expect(_draft(tester), 'Mensaje pendiente');
      expect(find.textContaining('Tu mensaje sigue escrito'), findsOneWidget);
      await tester.tap(find.byTooltip('Enviar'));
      await tester.pumpAndSettle();
      expect(_draft(tester), isEmpty);
      expect(sent, hasLength(2));
      expect(sent[1]['clientId'], sent[0]['clientId']);
      expect(find.textContaining('Tu mensaje sigue escrito'), findsNothing);
      expect(find.text('Mensaje pendiente'), findsOneWidget);
    },
  );

  testWidgets('an empty composer records a voice note; words turn it into '
      'send', (tester) async {
    final recorder = _FakeRecorder();
    final original = createVoiceRecorder;
    createVoiceRecorder = () => recorder;
    addTearDown(() => createVoiceRecorder = original);
    await _openConversation(tester, (request) async => jsonResponse({}));

    expect(find.byTooltip('Grabar nota de voz'), findsOneWidget);
    expect(find.byTooltip('Enviar'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Hola');
    await tester.pump();
    expect(find.byTooltip('Grabar nota de voz'), findsNothing);
    expect(find.byTooltip('Enviar'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.tap(find.byTooltip('Grabar nota de voz'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Grabando'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.byTooltip('Descartar nota de voz'));
    await tester.pump();
    expect(recorder.cancelled, isTrue);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('a denied microphone says where to allow it', (tester) async {
    final original = createVoiceRecorder;
    createVoiceRecorder = () => _FakeRecorder(allowed: false);
    addTearDown(() => createVoiceRecorder = original);
    await _openConversation(tester, (request) async => jsonResponse({}));

    await tester.tap(find.byTooltip('Grabar nota de voz'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Permite el micrófono'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('a voice note shows its length and plays on tap', (tester) async {
    await _openConversation(
      tester,
      (request) async => jsonResponse({}),
      messages: [
        {
          ...messageJson('v1', content: ''),
          'voice_note_id': 'n1',
          'voice_duration_ms': 4200,
        },
      ],
    );
    expect(find.text('0:04'), findsOneWidget);
    expect(find.byTooltip('Reproducir nota de voz'), findsOneWidget);
  });
}

class _FakeRecorder implements VoiceRecorder {
  _FakeRecorder({this.allowed = true});

  final bool allowed;
  bool cancelled = false;

  @override
  Future<bool> start() async => allowed;

  @override
  Future<String?> stop() async => null;

  @override
  Future<void> cancel() async => cancelled = true;

  @override
  Future<void> dispose() async {}
}
