# UPC-X Android

Flutter 3.47.4 estable · Dart 3.13.3 · Java 21 · SDK Android.

Cliente nativo del mismo marketplace que Angular. Implementa registro, verificación, acceso y recuperación, foto/publicación con revisión, catálogo, conversaciones, acuerdo, confirmaciones de ambos participantes, reseña y cancelación.

## Samsung por USB

1. Arrancar PostgreSQL, Mailpit y API desde `../upcx-api`.
2. Activar opciones de desarrollador y depuración USB en el Samsung; conectar un cable de datos y autorizar la laptop.
3. Ejecutar:

```bash
flutter pub get
adb devices
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=API_URL=http://127.0.0.1:8080
```

El túnel USB permite que `127.0.0.1:8080` del teléfono llegue a la API de la laptop. Los códigos locales se leen en Mailpit (http://localhost:8025) desde la laptop. No hace falta cuenta Google Play.

APK para pruebas:

```bash
flutter build apk --debug --dart-define=API_URL=http://127.0.0.1:8080
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

Después de reconectar el teléfono, repetir `adb reverse`. Para emulador Android sin túnel, compilar con `--dart-define=API_URL=http://10.0.2.2:8080`.

## Verificación

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
flutter build apk --debug
```

`tool/api_smoke.dart` verifica el cliente HTTP real de Flutter contra la API: sesión, compra compartida, envío de mensaje y salida. Ejecutar después de `UPCX_TEST_HANDOFF=/ruta/privada.json python3 scripts/smoke.py` desde el repositorio API:

```bash
UPCX_TEST_HANDOFF=/ruta/privada.json dart run tool/api_smoke.dart
```

El archivo contiene únicamente credenciales sintéticas de prueba, se crea con permiso 0600 y debe permanecer fuera de Git. Esta comprobación no sustituye ejecutar la app en el Samsung.

## Sesión y distribución

El token bearer se conserva con `flutter_secure_storage`, respaldado por el almacén seguro de Android; salir lo revoca en la API. `API_URL` se establece al compilar. HTTP está permitido únicamente en el manifiesto debug; producción requiere HTTPS.

El APK debug es para revisión local. La distribución de producción requiere configurar la clave de firma del titular; se eliminó la firma debug del perfil release. No se ha publicado en Google Play.

Pendientes del producto: evidencia opcional de pago, edición/retirada, ofertas continuas, favoritos, reportes/soporte e idioma adicional. Una conversación conserva un único acuerdo, también después de cancelar, según el modelo inicial. La interfaz y su accesibilidad deben validarse en el dispositivo físico.

## Estado de publicación

El código está publicado en `main` y `develop`. Los workflows están preparados en la rama local `feature/ci`; GitHub rechazó subirlos porque la credencial actual solo tiene `repo` y necesita además `workflow`. Las verificaciones descritas se ejecutaron localmente. No hay todavía una ejecución de CI remota verificada.
