# Eficiencia móvil

Trabajo del 3-nov-2026. Las cifras de este documento son de la compilación de perfil contra una API local; la API y la QA en la nube se registran en el [rendimiento de la API](https://github.com/UPC-X/upcx-api/blob/main/docs/rendimiento.md).

## Qué cambia

- Al elegir las fotos, comienza su preparación y carga con dos trabajos como máximo. Cada foto produce JPEG de hasta 1600 px, calidad 80, y miniatura de hasta 480 px, calidad 70. Se corrige orientación y se descarta EXIF. Las cargas correctas conservan su ID al reintentar Publicar. Cada casilla muestra carga, éxito o reintento; las dimensiones, orientación, EXIF y tamaños de cinco imágenes sintéticas se comprobaron en el teléfono descrito abajo.
- Las tarjetas usan `?variant=thumb`; la galería usa la imagen completa, permite precarga de la siguiente página y limita la resolución de decodificación. Solo las fotos públicas usan caché en disco. Los comprobantes se preparan a 2000 px, calidad 85, y se siguen viendo con `Image.network` autenticada, sin caché en disco.
- `MEDIA_URL` opcional apunta al origen CDN, por ejemplo `--dart-define=MEDIA_URL=https://media-staging.upcx.tech`. Las rutas son `listing/{id}/full` y `listing/{id}/thumb`, sin extensión. Sin esa opción se conserva `/api/images/{id}` y la redirección que decida la API.
- En el directorio de caché del sistema se guardan perfil, primera página de catálogo, opciones, favoritos y metadatos de bandeja. Cada clave incluye origen, idioma y digest de la sesión. No se guardan tokens, contraseñas, mensajes, vista previa del último mensaje ni comprobantes. Se elimina la caché JSON al cerrar sesión, expirar o eliminar la cuenta. Las instantáneas de más de siete días se descartan y se conservan 40 como máximo. Las búsquedas por texto no se escriben en disco. Una instantánea que esta versión no pueda leer cuenta como inexistente, así que nunca deja una pantalla cargando. El sistema puede borrarlas antes para recuperar espacio.
- Una mutación confirmada deja de usar sus listas afectadas durante esa ejecución, preservando perfil y opciones cuando siguen vigentes. El disco conserva esas listas para el siguiente arranque, que las pinta y las vuelve a leer enseguida: una lista de hace un momento es mejor que una pantalla vacía mientras despierta el servidor. Bloquear a alguien sí las borra del disco, para que esa persona no reaparezca ni por un momento, y un cambio de perfil o de términos borra la copia anterior del perfil y guarda la nueva. Un paso de un acuerdo alcanza también a catálogo y favoritos, porque puede reservar o vender el aviso. Un GET previo no puede volver a guardar la versión anterior; una carga de favoritos no sobrescribe acciones confirmadas ni cambios optimistas pendientes. Un error tardío de la sesión anterior tampoco puede cerrar una sesión nueva.
- Con token y perfil guardados se abre la sesión sin esperar `/auth/me`; la validación continúa en segundo plano y un 401 borra la sesión. Las escrituras siguen necesitando autorización real del servidor. El perfil aditivo de `/auth/login` evita la segunda petición cuando la API lo ofrece. Un aviso conocido se muestra antes de su consulta de actualización; si la API responde que ya no existe, se reemplaza por el error. El idioma se restaura antes que la sesión, porque las instantáneas se guardan por idioma.
- Las lecturas de la app instalada pueden reintentar fallos de conexión, tiempos de espera y 502/503/504 durante un máximo de 150 segundos. Antes de una escritura, tras diez minutos sin respuesta válida, se comparte una comprobación de `liveness`. Las escrituras no se repiten automáticamente. A los cuatro segundos aparece «Despertando el servidor», anunciado también a los lectores de pantalla. El cliente conserva conexiones inactivas hasta 60 segundos.
- Catálogo y bandeja evitan refrescar al cambiar de pestaña si se leyeron hace menos de 60 segundos; deslizar para actualizar y volver de una operación siguen permitiendo solicitar datos frescos. `meta` se comparte con TTL de una hora. Los errores de refresco conservan las listas visibles; si falla un cambio de filtros, las filas anteriores se retiran, porque no son resultados de esos filtros.
- El mensaje aparece antes de esperar al servidor, con estado Enviando. El éxito sustituye el provisional; un error lo retira y conserva el borrador y el mismo `clientId` para reintentar. El POST solicita `return=message`, compatible también con la respuesta antigua. El sondeo usa ETag y no descarga mensajes tras un 304; adapta su intervalo entre 5, 15 y 30 segundos, y vuelve a 5 al enviar. El ETag se guarda solo después de leer los mensajes que lo acompañan, para que un fallo no los oculte con un 304. El historial utiliza `ListView.builder`; al abrir, avanza por tramos hasta el último mensaje, porque la altura total solo es una estimación mientras no existan las últimas filas.
- El arranque Android muestra la marca X compartida con la web. En modo `--profile`, `upcx.performance` registra `first_frame`, `catalog_cached_content` y `catalog_network_content` y emite eventos de Timeline. No envía telemetría ni datos de estudiantes.
- CI cancela ejecuciones anteriores de la misma rama, omite cambios solo documentales y reutiliza Flutter, pub, Gradle y NDK. El cliente HTTP sigue compilando con Dart puro para la integración entre repositorios.

## Validación física local del 3-nov-2026

Se repitió con el código final una corrida instrumentada en **Samsung SM-S938B, Android 16, arm64**, con Flutter en modo **profile** y el paquete separado **UPC-X Perf**. La aplicación QA instalada no se sustituyó y no hubo distribución Firebase. Evidencia agregada sin serial, cuentas, tokens ni mensajes: [device-results.json](device-results.json). El SHA256 del APK del harness queda registrado en ese archivo, antes de reemplazar el artefacto local por una compilación normal para medir arranque frío.

| Medida | Resultado de esta corrida |
|---|---:|
| Login HTTP y almacenamiento seguro nativo | 199 ms |
| Catálogo por red local | 26 ms |
| Catálogo visible desde disco con proxy HTTP 503 | 91 ms |
| Banner de despertar observado | 4053 ms |
| Preparación, inspección y subida de cinco parejas full/thumb, máximo dos trabajos | 711 ms |
| Preparación por foto | 130–185 ms |
| Subida de cada pareja de variantes | 62–83 ms |
| Preparar comprobante, máximo 2000 px | 110 ms |
| Confirmación HTTP del mensaje | 21 ms |
| Intervalo adaptativo después de sondeos sin cambios | 15 s |

Los cinco JPEG de entrada sumaron **16.201.497 bytes**. Los full preparados sumaron **4.175.207 bytes**, y sus thumbnails **348.273 bytes**: el conjunto subido fue **4.523.480 bytes**, un **72,08 % menos** que los originales JPEG sintéticos. Cada full quedó dentro de 1600 px y cada thumb dentro de 480 px; ambos sin EXIF. La imagen de píxeles horizontales con EXIF Orientation 6 produjo físicamente 1200×1600 y su miniatura 360×480, sin depender de metadata para mostrarse vertical. El comprobante preparado quedó en 2000×1500, sin EXIF; este paso no lo subió a almacenamiento público.

**Alcance de la evidencia:** es una sola ejecución y cinco imágenes distintas, no un promedio de múltiples corridas, una mediana de dispositivos ni un percentil de producción. La red fue USB hacia una API en la computadora: no incluye R2, Render, Lima–Ohio ni una conexión móvil. La falta de disponibilidad se simuló con HTTP 503; no se activó modo avión ni se midió un despertar real de Render.

Los 91 ms corresponden a pintar el catálogo desde disco **en un proceso ya iniciado** por integration_test. Es evidencia de esa restauración, no de un arranque frío completo de Android. La inserción optimista observada tomó 0 ms con la resolución del reloj, pero se comprobó en el modelo del controlador; no se midió el primer frame de la pantalla del chat. Los 711 ms tampoco incluyen el POST final de publicación ni el botón Publicar y su navegación. Por tanto estos datos no acreditan las metas completas de arranque frío, aparición visual del mensaje o botón Publicar en menos de un segundo.

La guía [device-benchmark.md](device-benchmark.md) permite repetir el recorrido y describe el procedimiento local utilizado para evitar el fallo nativo del compilador de Windows, sin cambiar la optimización del perfil Android. La evidencia física no cambia por sí sola el veredicto M-05 del informe.

## Arranque frío

Medido el mismo día en ese teléfono con `lib/main.dart` en modo perfil y el código final. El proceso se detuvo antes de cada arranque y Android informó `COLD` en todos. Son cinco arranques por caso; cada celda da la mediana, con mínimo y máximo, en milisegundos desde el intent. Datos: [device-cold-start.json](device-cold-start.json).

| Caso | TotalTime de Android | Primer frame | Catálogo desde disco | Catálogo desde la API |
|---|---:|---:|---:|---:|
| API disponible | 260 (259–274) | 258 (232–271) | 309 (299–323) | 331 (329–380) |
| Proxy con HTTP 503 | 256 (249–265) | 262 (249–267) | 308 (297–314) | — |
| Conexión rechazada | 255 (247–268) | 258 (250–265) | 303 (296–312) | — |

La meta de contenido en menos de un segundo se cumple en este teléfono en los tres casos. La marca de catálogo se registra cuando el controlador ya tiene filas, no cuando un frame las muestra; una captura a los seis segundos confirmó el contenido en pantalla. Es un teléfono de gama alta con la API local por USB: no representa otros dispositivos, modo avión ni el despertar real de Render.

## Comprobado en el teléfono con la app

También con el código final y datos sintéticos:

- **Servidor dormido:** con el proxy en 503, a los seis segundos se ve el catálogo con sus fotos y el aviso «Despertando el servidor». Un aviso conocido abre con sus datos, y al responder la API el aviso desaparece.
- **Chat largo:** una conversación de 464 mensajes, con filas muy altas, abre en su último mensaje.
- **Enviar:** el mensaje ya estaba en pantalla en una captura terminada 0,40 s después del toque, contando la propia captura. Es una cota superior, no una medición por frame.
- **Inglés:** el arranque en frío conserva el idioma y muestra sus instantáneas.
- **Cerrar sesión:** las instantáneas pasan de 6 a 0, y un arranque sin sesión con el servidor dormido no muestra datos anteriores. La caché de imágenes se conserva, porque solo guarda fotos públicas de avisos: los comprobantes usan `Image.network`, sin disco.

**Corregido tras la QA (11):** al abrir con el servidor dormido, el catálogo mostraba tarjetas vacías si la ejecución anterior había terminado sin volver a leerlo. Pasaba tras un cambio confirmado, como tocar un corazón o pausar un aviso, porque se borraba del disco, y tras cambiar de idioma, porque cada idioma tiene su copia y el cambio no vuelve a pedir datos. Ahora el siguiente arranque pinta la última copia y la vuelve a leer enseguida. Cambiar de idioma también la conserva: solo las opciones de filtros vienen traducidas, y esas siguen sin copia hasta la primera lectura en ese idioma.

## Verificaciones que quedan separadas

Sin medir: botón Publicar hasta la confirmación, porque el recorrido no abre el selector de fotos del sistema en un teléfono personal, y primer frame del mensaje con precisión de frame. Modo avión real: esta compilación apunta a `127.0.0.1` por USB, de modo que el modo avión no cambia su conexión; requiere una QA firmada contra un origen público. La validación contra R2/CDN y Render suspendido requiere el entorno correspondiente y se documenta aparte. El objetivo completo de menos de un segundo sigue sujeto a esas mediciones.

La arquitectura de la APK QA se conserva hasta confirmar que todos los teléfonos del grupo son ARM64. El equipo conectado sí informó arm64; eso no acredita la arquitectura de los otros cuatro teléfonos.
