import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';

class MemoryLocaleStore implements LocaleStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String language) async {
    value = language;
  }
}

class PendingLocaleStore extends MemoryLocaleStore {
  final pending = Completer<String?>();
  @override
  Future<String?> read() => pending.future;
}

void main() {
  test(
    'a late saved locale cannot replace the selection made during startup',
    () async {
      final store = PendingLocaleStore();
      final controller = LocaleController(store: store);
      final restoring = controller.restore();
      await controller.setLanguage('en');
      store.pending.complete('es');
      await restoring;
      expect(controller.locale.languageCode, 'en');
      expect(store.value, 'en');
      controller.dispose();
    },
  );
  tearDown(() => currentLanguage = 'es');
  test('a language survives restart and an unknown saved locale falls back to Spanish', () async {
    final store = MemoryLocaleStore();
    final first = LocaleController(store: store);
    await first.setLanguage('en');
    final restarted = LocaleController(store: store);
    await restarted.restore();
    expect(restarted.locale.languageCode, 'en');
    store.value = 'xx';
    await restarted.restore();
    expect(restarted.locale.languageCode, 'es');
  });

  testWidgets('English interface copy leaves authored content untouched', (
    tester,
  ) async {
    currentLanguage = 'en';
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en', 'US'),
        home: Column(children: [UiText('Perfil'), Text('Perfil')]),
      ),
    );
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Perfil'), findsOneWidget);
  });
}
