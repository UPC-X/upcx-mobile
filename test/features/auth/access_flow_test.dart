import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:upcx_mobile/app.dart';
import 'package:upcx_mobile/core/api/token_store.dart';
import 'package:upcx_mobile/core/api/upcx_api.dart';
import 'package:upcx_mobile/core/l10n/locale_controller.dart';
import 'package:upcx_mobile/core/models/models.dart';
import 'package:upcx_mobile/core/session/session_controller.dart';
import 'package:upcx_mobile/core/theme/upcx_theme.dart';
import 'package:upcx_mobile/features/auth/auth_fields.dart';
import 'package:upcx_mobile/features/auth/verify_code_screen.dart';

import '../../support/fixtures.dart';

const _email = 'synthetic@upc.edu.pe';
const _password = 'contraseña-sintética-2026';
const _mailRoutes = {
  '/api/auth/register',
  '/api/auth/resend',
  '/api/auth/forgot',
};

/// Answers access requests and records them, so a test can tell which ones sent an email.
class _FakeAccess {
  _FakeAccess({this.onLogin});

  final http.Response Function()? onLogin;
  final paths = <String>[];
  final bodies = <String, Map<String, dynamic>>{};

  http.Response respond(http.Request request) {
    final path = request.url.path;
    if (path.startsWith('/api/auth/') && path != '/api/auth/me') {
      paths.add(path);
      bodies[path] = jsonDecode(request.body) as Map<String, dynamic>;
    }
    return switch (path) {
      '/api/auth/login' => onLogin?.call() ?? jsonResponse({'token': 'nuevo'}),
      '/api/auth/register' ||
      '/api/auth/forgot' ||
      '/api/auth/resend' => jsonResponse({'challengeId': 'challenge-1'}),
      '/api/auth/verify' ||
      '/api/auth/reset' => jsonResponse({'message': 'Listo'}),
      _ => shellResponse(request),
    };
  }
}

Future<void> _pumpApp(
  WidgetTester tester,
  _FakeAccess access,
  TokenStore tokens,
) async {
  final api = UpcxApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async => access.respond(request)),
  );
  await tester.pumpWidget(UpcxApp(api: api, tokens: tokens));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the legal link clears the navigation bar of the phone', (
    tester,
  ) async {
    tester.view.viewPadding = const FakeViewPadding(bottom: 144);
    tester.view.padding = const FakeViewPadding(bottom: 144);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    await _pumpApp(tester, _FakeAccess(), MemoryTokenStore());

    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();

    final view = tester.view;
    final barTop = (view.physicalSize.height - 144) / view.devicePixelRatio;
    expect(
      tester.getBottomLeft(find.text('Información de uso y privacidad')).dy,
      lessThanOrEqualTo(barTop),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a password opens the app without sending any email', (
    tester,
  ) async {
    final access = _FakeAccess();
    final tokens = MemoryTokenStore();
    await _pumpApp(tester, access, tokens);

    await tester.enterText(find.byType(EmailField), _email);
    await tester.enterText(find.byType(PasswordField), _password);
    await _tap(tester, 'Entrar');

    expect(access.paths, ['/api/auth/login']);
    expect(access.bodies['/api/auth/login'], {
      'email': _email,
      'password': _password,
    });
    expect(await tokens.read(), 'nuevo');
    expect(find.text('Entrar'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a refused password stays on the form and shows why', (
    tester,
  ) async {
    final access = _FakeAccess(
      onLogin: () =>
          jsonResponse({'message': 'Credenciales incorrectas.'}, 401),
    );
    final tokens = MemoryTokenStore();
    await _pumpApp(tester, access, tokens);

    await tester.enterText(find.byType(EmailField), _email);
    await tester.enterText(find.byType(PasswordField), 'equivocada');
    await _tap(tester, 'Entrar');

    expect(find.text('Credenciales incorrectas.'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(await tokens.read(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('nothing is requested before the access form is valid', (
    tester,
  ) async {
    final access = _FakeAccess();
    await _pumpApp(tester, access, MemoryTokenStore());

    await tester.enterText(find.byType(EmailField), 'alguien@gmail.com');
    await _tap(tester, 'Entrar');

    expect(find.text('Usa un correo @upc.edu.pe.'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña.'), findsOneWidget);
    expect(access.paths, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('creating an account takes one code and then signs in', (
    tester,
  ) async {
    final access = _FakeAccess();
    final tokens = MemoryTokenStore();
    await _pumpApp(tester, access, tokens);

    await _tap(tester, 'Crear cuenta');
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Estudiante Sintético',
    );
    await tester.enterText(find.byType(EmailField), _email);
    await tester.enterText(find.byType(PasswordField).at(0), 'corta');
    await tester.enterText(find.byType(PasswordField).at(1), 'distinta');
    await _tap(tester, 'Crear cuenta');
    expect(
      find.text('La contraseña debe tener entre 12 y 72 caracteres.'),
      findsOneWidget,
    );
    expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);

    await tester.enterText(find.byType(PasswordField).at(0), _password);
    await tester.enterText(find.byType(PasswordField).at(1), _password);
    await _tap(tester, 'Crear cuenta');
    expect(
      find.text('Acepta los términos de uso para crear tu cuenta.'),
      findsOneWidget,
    );
    expect(access.paths, isEmpty);

    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await _tap(tester, 'Crear cuenta');
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(access.bodies['/api/auth/register'], {
      'name': 'Estudiante Sintético',
      'email': _email,
      'password': _password,
      'termsVersion': currentTermsVersion,
    });

    await tester.enterText(find.byType(CodeField), '123456');
    await _tap(tester, 'Verificar y entrar');

    expect(access.paths, [
      '/api/auth/register',
      '/api/auth/verify',
      '/api/auth/login',
    ]);
    expect(access.paths.where(_mailRoutes.contains), hasLength(1));
    expect(await tokens.read(), 'nuevo');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failed sign-in after the code does not spend another code', (
    tester,
  ) async {
    var logins = 0;
    final access = _FakeAccess(
      onLogin: () => ++logins == 1
          ? jsonResponse({'message': 'Sin servicio.'}, 503)
          : jsonResponse({'token': 'nuevo'}),
    );
    final tokens = MemoryTokenStore();
    final api = UpcxApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async => access.respond(request)),
    );
    final session = SessionController(api: api, tokens: tokens);
    final locales = LocaleController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: locales),
        ],
        child: MaterialApp(
          theme: buildUpcxTheme(),
          home: const VerifyCodeScreen(
            args: VerifyArgs(
              challengeId: 'challenge-1',
              email: _email,
              password: _password,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(CodeField), '123456');
    await tester.tap(find.text('Verificar y entrar'));
    await tester.pumpAndSettle();
    expect(session.status, isNot(SessionStatus.signedIn));
    expect(find.textContaining('Sin servicio.'), findsOneWidget);

    await tester.tap(find.text('Verificar y entrar'));
    await tester.pumpAndSettle();

    expect(access.paths, [
      '/api/auth/verify',
      '/api/auth/login',
      '/api/auth/login',
    ]);
    expect(session.status, SessionStatus.signedIn);
    expect(await tokens.read(), 'nuevo');
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    locales.dispose();
    api.close();
  });

  testWidgets('recovery creates the password and signs in', (tester) async {
    final access = _FakeAccess();
    final tokens = MemoryTokenStore();
    await _pumpApp(tester, access, tokens);

    await tester.enterText(find.byType(EmailField), _email);
    await _tap(tester, '¿Olvidaste tu contraseña o aún no tienes una?');
    await _tap(tester, 'Enviar código');
    expect(access.bodies['/api/auth/forgot'], {'email': _email});
    expect(find.textContaining('Si $_email tiene cuenta'), findsOneWidget);

    await tester.enterText(find.byType(CodeField), '123456');
    await tester.enterText(find.byType(PasswordField).at(0), _password);
    await tester.enterText(find.byType(PasswordField).at(1), _password);
    await _tap(tester, 'Guardar y entrar');

    expect(access.paths, [
      '/api/auth/forgot',
      '/api/auth/reset',
      '/api/auth/login',
    ]);
    expect(access.bodies['/api/auth/reset'], {
      'challengeId': 'challenge-1',
      'code': '123456',
      'password': _password,
    });
    expect(await tokens.read(), 'nuevo');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('recovery asks for the six digits before saving', (tester) async {
    final access = _FakeAccess();
    await _pumpApp(tester, access, MemoryTokenStore());

    await tester.enterText(find.byType(EmailField), _email);
    await _tap(tester, '¿Olvidaste tu contraseña o aún no tienes una?');
    await _tap(tester, 'Enviar código');
    await tester.enterText(find.byType(PasswordField).at(0), _password);
    await tester.enterText(find.byType(PasswordField).at(1), _password);
    await _tap(tester, 'Guardar y entrar');

    expect(find.text('Ingresa los 6 dígitos del código.'), findsOneWidget);
    expect(access.paths, ['/api/auth/forgot']);
    await tester.pumpWidget(const SizedBox());
  });

  test('a password follows the limits of the API', () {
    expect(newPasswordError('corta'), isNotNull);
    expect(newPasswordError('a' * 12), isNull);
    expect(newPasswordError('a' * 72), isNull);
    expect(newPasswordError('a' * 73), isNotNull);
    // Seventy letters that take more than 72 bytes.
    expect(newPasswordError('ñ' * 37), isNotNull);
  });
}
