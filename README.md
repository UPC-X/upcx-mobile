# UPC-X Android

Flutter 3.47.4 estable · Dart 3.13.3 · Java 21 · SDK Android.

Cliente Android del marketplace UPC-X. Consume la misma API que la web (`upcx-api`).

## Samsung por USB

1. Arrancar PostgreSQL, Mailpit y la API desde `../upcx-api`.
2. Activar las opciones de desarrollador y la depuración USB en el teléfono; conectar el cable de datos y autorizar la computadora.
3. Ejecutar:

```bash
flutter pub get
adb devices
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=API_URL=http://127.0.0.1:8080
```

El túnel `adb reverse` hace que `127.0.0.1:8080` del teléfono llegue a la API de la computadora. Los códigos de verificación locales se leen en Mailpit (<http://localhost:8025>). No hace falta una cuenta de Google Play. Tras reconectar el teléfono, repetir `adb reverse`. En un emulador sin túnel, usar `--dart-define=API_URL=http://10.0.2.2:8080`.

APK de depuración:

```bash
flutter build apk --debug --dart-define=API_URL=http://127.0.0.1:8080
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

## Verificación

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
flutter build apk --debug
```

`tool/api_smoke.dart` prueba el cliente HTTP real contra la API. Necesita el archivo de credenciales sintéticas que genera `scripts/smoke.py` del repositorio de la API (`UPCX_TEST_HANDOFF=/ruta/privada.json`); ese archivo debe quedar fuera de Git.

```bash
UPCX_TEST_HANDOFF=/ruta/privada.json dart run tool/api_smoke.dart
```

## Sesión y distribución

El token bearer se guarda con `flutter_secure_storage`, respaldado por el almacén seguro de Android; cerrar sesión lo revoca en la API. `API_URL` se define al compilar. El tráfico HTTP solo está permitido en el manifiesto de depuración; producción exige HTTPS.

El APK de depuración es para revisión local. Una distribución de producción requiere la clave de firma del titular, que no forma parte del repositorio. No se ha publicado en Google Play.

## Pendientes

Pendientes del producto: evidencia opcional de pago, edición/retirada, ofertas continuas, favoritos, reportes/soporte e idioma adicional. Una conversación conserva un único acuerdo, también después de cancelar, según el modelo inicial. La interfaz y su accesibilidad deben validarse en el dispositivo físico.
