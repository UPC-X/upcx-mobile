import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/features/profile/blocks_screen.dart';

Map<String, dynamic> _row(String id, String name) => {
  'student_id': id,
  'name': name,
  'created_at': '2026-10-19T10:00:00Z',
};

http.Response _page(List<Map<String, dynamic>> rows, int total) =>
    http.Response(jsonEncode(rows), 200, headers: {'X-Total-Count': '$total'});

Future<void> _open(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) send,
) async {
  final api = UpcxApi(baseUrl: 'http://api.test', client: MockClient(send));
  addTearDown(api.close);
  await tester.pumpWidget(
    Provider.value(
      value: api,
      child: MaterialApp(theme: buildUpcxTheme(), home: const BlocksScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('nobody blocked says so', (tester) async {
    await _open(tester, (request) async => _page([], 0));

    expect(find.text('No has bloqueado a nadie.'), findsOneWidget);
    expect(find.text('Cargar más'), findsNothing);
  });

  testWidgets('pages through the blocked people by their exact total', (
    tester,
  ) async {
    final offsets = <String?>[];
    await _open(tester, (request) async {
      final offset = request.url.queryParameters['offset'];
      offsets.add(offset);
      return offset == '0'
          ? _page([_row('s1', 'Diego Mendoza')], 2)
          : _page([_row('s2', 'Camila Rojas')], 2);
    });

    expect(find.text('Diego Mendoza'), findsOneWidget);
    expect(find.text('Desde el 19/10/2026'), findsOneWidget);
    expect(find.text('Camila Rojas'), findsNothing);

    await tester.tap(find.text('Cargar más'));
    await tester.pumpAndSettle();

    expect(offsets, ['0', '1']);
    expect(find.text('Camila Rojas'), findsOneWidget);
    expect(find.text('Cargar más'), findsNothing);
  });

  testWidgets('unblocking removes the person and a failure keeps them', (
    tester,
  ) async {
    final removed = <String>[];
    await _open(tester, (request) async {
      if (request.method == 'DELETE') {
        removed.add(request.url.path);
        return removed.length == 1
            ? http.Response(
                jsonEncode({'message': 'No se pudo completar.'}),
                409,
              )
            : http.Response(
                jsonEncode({'message': 'Persona desbloqueada.'}),
                200,
              );
      }
      return _page([_row('s1', 'Diego Mendoza')], 1);
    });

    await tester.tap(find.text('Desbloquear'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo completar.'), findsOneWidget);
    expect(find.text('Diego Mendoza'), findsOneWidget);

    await tester.tap(find.text('Desbloquear'));
    await tester.pumpAndSettle();

    expect(removed.last, '/api/students/s1/block');
    expect(find.text('Diego Mendoza'), findsNothing);
    expect(find.text('No has bloqueado a nadie.'), findsOneWidget);
  });
}
