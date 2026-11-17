# UPC-X Android

Flutter 3.47.4 estable · Dart 3.13.3 · Java 21 · SDK Android.

Cliente Android del marketplace UPC-X. Consume la misma API que la web (`upcx-api`).

La preparación de fotos, caché, recuperación del servidor dormido y medición en modo perfil se describen en [rendimiento móvil](docs/rendimiento.md).

## Samsung por USB

1. Arrancar PostgreSQL, Mailpit y la API desde `../upcx-api`.
2. Activar las opciones de desarrollador y la depuración USB en el teléfono; conectar el cable de datos y autorizar la computadora.
3. Ejecutar:

```bash
flutter pub get
adb devices
adb reverse tcp:8080 tcp:8080
flutter run --flavor qa --dart-define=API_URL=http://127.0.0.1:8080
```

El túnel `adb reverse` hace que `127.0.0.1:8080` del teléfono llegue a la API de la computadora. Los códigos de verificación locales se leen en Mailpit (<http://localhost:8025>). No hace falta una cuenta de Google Play. Tras reconectar el teléfono, repetir `adb reverse`. En un emulador sin túnel, usar `--dart-define=API_URL=http://10.0.2.2:8080`.

APK de depuración:

```bash
flutter build apk --debug --flavor qa --dart-define=API_URL=http://127.0.0.1:8080
adb install -r build/app/outputs/flutter-apk/app-qa-debug.apk
```

Para medir rendimiento en el teléfono físico, usar `flutter run --profile --flavor perf --dart-define=API_URL=http://127.0.0.1:8080`: se instala aparte, como **UPC-X Perf**, y no reemplaza una QA instalada. Las variantes `perfProfile` y `qaProfile` permiten HTTP únicamente hacia `127.0.0.1` mediante el túnel USB. Los demás destinos conservan HTTPS; esta excepción local no se incluye en producción ni en QA release. El modo debug sirve para diagnosticar errores, pero sus tiempos no representan el rendimiento de entrega.

## Verificación

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
flutter build apk --debug --flavor qa
```

`tool/api_smoke.dart` prueba el cliente HTTP real contra la API. Necesita el archivo de credenciales sintéticas que genera `scripts/smoke.py` del repositorio de la API (`UPCX_TEST_HANDOFF=/ruta/privada.json`); ese archivo debe quedar fuera de Git.

```bash
UPCX_TEST_HANDOFF=/ruta/privada.json dart run tool/api_smoke.dart
```

## Coordinación y cierre

Fotos, respuestas y notas de voz del chat, y el trato sin lugar ni hora, necesitan el contrato 0.12.0 de `upcx-api`. La API decide las reglas; la app las muestra y envía lo que cada paso necesita. Contra una API anterior, el texto sigue disponible, pero no el envío de fotos ni de audios.

El trato aparece en una barra bajo el nombre de la conversación. «Cerrar trato» acuerda el precio, que parte del precio del aviso. Lugar y hora son opcionales: «Fijar lugar y hora» propone un lugar de la sede y mañana al mediodía, y solo un trato con hora admite reportar inasistencia. Aceptar, confirmar la entrega y calificar se hacen desde el chat. «Detalle del trato» conserva cancelación, inasistencia y acuerdos anteriores.

El compositor ofrece respuestas rápidas, texto, galería, cámara y notas de voz. Sin texto, el botón redondo graba hasta dos minutos; al escribir, envía. Mantener un mensaje abre «Responder» y, si es recibido, «Reportar». Fotos y audios son privados para los dos participantes, y el comprobante de pago se manda como foto en el chat.

- A lo sumo un acuerdo abierto por conversación. Tras una cancelación (motivo opcional, hasta 300 caracteres) o una inasistencia se puede proponer otro en el mismo chat, hasta tres no concretados. El precio puede ser 0.
- Cada paso envía el `dealId` que muestra la pantalla, y aceptar envía también su `revision`. Si la pantalla quedó desactualizada, la API responde 409 con un `code` y la app vuelve a leer el hilo.
- Si el trato fijó hora, la inasistencia se declara desde 15 minutos después del encuentro y sin confirmaciones de entrega.
- Si nadie confirma la entrega en los siete días posteriores al encuentro, o al acuerdo cuando no hubo hora, la API cancela el acuerdo. La app atribuye el paso `expired` a UPC-X y explica el cierre en el detalle del trato.
- Una oferta continua no reserva el aviso ni se marca como vendida: tras completar una compra, el mismo comprador puede coordinar otra.
- «Detalle del trato» muestra los pasos del acuerdo y los acuerdos anteriores. `?acuerdo=<id>` en `/chats/:id/cierre` abre un acuerdo anterior para reseñarlo; los enlaces antiguos a `/chats/:id/comprobante` llevan ahí.
- La app ya no tiene pantalla de comprobantes. Los que se enviaron antes siguen guardados en la API. UPC-X no verifica pagos.
- Reseñas: una por participante y acuerdo completado, de 1 a 5 estrellas y comentario opcional de hasta 1000 caracteres.

## Notificaciones y contadores

La campana de Inicio y Perfil abre las notificaciones de tratos y reseñas. Se pueden filtrar sin leer, marcar una o todas y abrir el acuerdo original, aunque sea anterior. Los mensajes permanecen en Chats y no generan otra notificación.

Las insignias usan `/me/summary`, con conteos exactos independientes de las páginas visibles. El resumen se actualiza cada 30 segundos mientras la app está en primer plano y al leer mensajes o notificaciones. Un chat abierto consulta cada 5 segundos solo mensajes posteriores al último recibido y las condiciones sin volver a bajar los mensajes. Cada envío lleva un `clientId` que se conserva al reintentar una respuesta perdida.

Guardados, Chats y Mis avisos cargan páginas con `X-Total-Count`; los corazones usan `is_favorite` del aviso. Mis avisos filtra por estado; «Volver a publicar» crea otro aviso con los datos y las fotos existentes. El perfil público muestra la cantidad de avisos activos del servidor.

## Sesión y distribución

Se entra con correo y contraseña, sin gastar correo. Solo crear la cuenta, recuperar el acceso o eliminar la cuenta envían un código; quien no tiene contraseña la crea desde la recuperación, que además cierra las sesiones de otros dispositivos. La sesión sigue abierta hasta pasar 30 días sin usar la app.

El token bearer se guarda con `flutter_secure_storage`, respaldado por el almacén seguro de Android; cerrar sesión lo revoca en la API. `API_URL` y `MEDIA_URL` se definen al compilar: sin `MEDIA_URL` las fotos pasan por la API y esperan a que despierte. El tráfico HTTP solo está permitido en el manifiesto de depuración; producción exige HTTPS.

El APK de depuración es para revisión local. Una distribución de producción requiere la clave de firma del titular, que no forma parte del repositorio. No se ha publicado en Google Play.

## Seguridad y cuenta

Desde el perfil de otra persona y desde la conversación, «Reportar o bloquear» envía un reporte con motivo y detalle opcional, y bloquea o desbloquea; cada mensaje recibido se puede reportar como referencia. La API decide con `contact_closed`: mientras esté activo, la conversación cambia el redactor por un aviso, no permite proponer ni aceptar, y deja cancelar, confirmar o cerrar un acuerdo abierto. Perfil lista a las personas bloqueadas y abre «Eliminar mi cuenta», que explica qué se borra y qué se conserva y confirma con un código enviado al correo.

`currentTermsVersion` en `lib/core/models/models.dart` es la versión de los términos que muestra este build y debe coincidir con `CurrentTerms.VERSION` de la API; `tool/api_smoke.dart` lo comprueba. Si la sesión inicia sin aceptar la versión vigente, o la API responde `terms.acceptance_required`, la app abre la aceptación sobre la pantalla actual, sin perder lo escrito. «Ahora no» deja un aviso sobre la navegación.

## Reportes y soporte

En el detalle de un aviso ajeno, «Reportar aviso» envía el motivo y un detalle opcional. El aviso sigue disponible. Si es propio y está en revisión, el detalle lo indica; los demás no ven esa marca. Perfil abre Soporte: la consulta se registra y la pantalla muestra el número de recepción.

## Perfil, reputación e historial

Perfil permite corregir el nombre y editar campus, carrera, ciclo y número de cobro. Un número nuevo o cambiado tiene exactamente nueve dígitos. El teléfono permanece privado en el perfil y nunca se añade al catálogo ni al perfil público. Se retiró el botón para compartirlo: un número escrito voluntariamente en el chat lleva una nota sobre las funciones que quedan dentro de UPC-X, sin impedir el envío.

«Mi reputación» muestra el total exacto de operaciones completadas como comprador o vendedor, promedio, valoraciones positivas (4 o 5 estrellas), desglose y reseñas paginadas. El servidor cuenta la última reseña por autor para el promedio y su desglose. Historial separa Compras y Ventas y abre el acuerdo original. «Mis consultas» permite seguir los tickets propios con paginación y estados del servidor.

Las tarjetas del catálogo y el detalle muestran estrellas cuando hay reseñas y ventas cuando hay tratos completados como vendedor. Los campos `seller_rating`, `seller_review_count` y `seller_sales_count` ausentes se leen como cero para conservar compatibilidad, sin pintar una calificación ficticia.

## Español e inglés

El selector está en Acceso y Perfil. Español latinoamericano es el valor inicial y fallback; inglés usa `en_US`. La preferencia se guarda en el almacén del dispositivo y se conserva al cerrar sesión; cada petición envía el `Accept-Language` elegido. Las etiquetas de metadatos mantienen sus valores de contrato y muestran su `label` localizado. Los títulos, mensajes y reseñas escritos por estudiantes se presentan tal como fueron enviados. Las fechas usan día/mes y hora de 24 horas en español, mes/día y AM/PM en inglés; los importes permanecen en soles.

## Variantes y distribución

`qa` instala `pe.edu.upc.upcx_mobile.qa` con nombre **UPC-X QA**, separado de `prod` (`pe.edu.upc.upcx_mobile`). Para revisión remota se compila con el entorno HTTPS correspondiente:

```bash
flutter build apk --debug --flavor qa --dart-define=API_URL="$QA_API_ORIGIN"
```

Una entrega QA o producción firmada requiere las cuatro variables de entorno `UPCX_KEYSTORE_PATH`, `UPCX_KEYSTORE_PASSWORD`, `UPCX_KEY_ALIAS` y `UPCX_KEY_PASSWORD`, suministradas por el titular o el almacén de secretos del CI. Una compilación release falla claramente si falta alguna; las claves y credenciales temporales están excluidas de Git.

```bash
flutter build apk --release --flavor qa --dart-define=API_URL="$QA_API_ORIGIN" --dart-define=MEDIA_URL=https://media-staging.upcx.tech --build-number=2
flutter build apk --release --flavor prod --dart-define=API_URL=https://api.upcx.tech --dart-define=MEDIA_URL=https://media.upcx.tech --build-number=2
```

Salidas: `build/app/outputs/flutter-apk/app-qa-debug.apk`, `app-qa-release.apk` o `app-prod-release.apk`. El número de build debe crecer al distribuir. Compilar un artefacto no acredita su publicación ni instalación por testers; Firebase App Distribution depende de la configuración externa del workflow.

El repositorio implementa Android. La variante iOS del informe es un prototipo y no un binario publicado. El 27/10/2026 se inició la revisión física local en Samsung SM-S938B con Android 16 y API por USB, usando datos sintéticos: acceso por código, catálogo, búsqueda, navegación y teclado. Las regresiones automatizadas cubren texto al 200 %, navegación e insets. TalkBack, los permisos de fotos, una matriz mayor de dispositivos y la aceptación remota requieren validación adicional. Los puntos de encuentro son sugerencias de UPC-X por sede; no acreditan autorización de la universidad.
