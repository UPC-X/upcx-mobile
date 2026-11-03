# Banco físico Android

Este recorrido usa el plugin nativo real, Flutter en modo perfil y la API local con datos sintéticos. La variante `perf` se instala como `pe.edu.upc.upcx_mobile.perf`, **UPC-X Perf**: no sustituye UPC-X QA ni producción. El manifiesto `perfProfile` permite HTTP exclusivamente a `127.0.0.1`, mediante túneles USB. No publica APK ni usa Firebase.

## Preparar el entorno

El responsable del banco prepara una base local aislada, Mailpit y tres puertos:

- `8080`: API local real.
- `8086`: proxy de esa API; al solicitar suspensión devuelve HTTP 503 y al despertar reanuda el tráfico.
- `8085`: cinco JPEG sintéticos de 12 MP, configuración de cuentas sintéticas y control del proxy.

`GET http://127.0.0.1:8085/config.json` entrega `email`, `password`, `conversationId` y `fixtureUrls` (cinco URL). Una imagen debe contener píxeles 4000×3000 y EXIF Orientation 6, con `orientation6` en su nombre; otra debe ser 3000×4000. El perfil tiene los términos aceptados y la conversación permite enviar un mensaje sintético. `GET /control?state=sleep` y `?state=awake` controlan el proxy. Ninguna URL puede apuntar a un hostname remoto.

El archivo local excluido de Git `build/device-defines.json` solo necesita:

```json
{"API_URL":"http://127.0.0.1:8086","PERF_FIXTURE_BASE":"http://127.0.0.1:8085"}
```

Las credenciales se descargan de la configuración sintética al ejecutar; no se guardan en el informe. El paquete separado utiliza su propio almacén seguro Android, sin acceder a la sesión de QA.

```powershell
adb reverse tcp:8080 tcp:8080
adb reverse tcp:8085 tcp:8085
adb reverse tcp:8086 tcp:8086
flutter drive --profile --flavor perf --driver=test_driver/performance_driver.dart --target=integration_test/performance_test.dart --dart-define-from-file=build/device-defines.json -d DEVICE_ID
```

El driver guarda `build/device-performance.json` incluso si una comprobación falla. Un archivo incompleto no acredita un recorrido aprobado: exigir `completed: true` y salida 0. Los archivos bajo `build/` permanecen fuera de Git; copiar únicamente métricas agregadas y revisadas a documentación.

## Qué mide y qué comprueba

1. Login HTTP, guardado real en Android Secure Storage y perfil incluido en la respuesta.
2. Descarga de las cinco imágenes a una carpeta temporal de la app, antes de iniciar el lote medido. Luego prepara y sube con un máximo de dos trabajos simultáneos. Registra tiempo por foto, bytes de entrada, tamaño y dimensiones de full/thumb y tiempo de envío.
3. Comprueba full ≤1600 px, thumb ≤480 px y ausencia de EXIF. La variante Orientation 6 debe producir píxeles físicamente verticales. Un comprobante se prepara a ≤2000 px y también sin EXIF, sin subirlo a un bucket público.
4. Lee el catálogo real, inserta el mensaje optimista en el modelo antes de su confirmación HTTP y comprueba el sondeo adaptativo tras respuestas sin cambios. Este paso no abre ConversationScreen ni mide un frame del mensaje.
5. Cierra esos controladores, activa HTTP 503 y crea otra instancia de API y la aplicación visible. Mide hasta que el primer aviso aparece desde el snapshot de disco, comprueba el aviso de despertar alrededor de cuatro segundos y recupera la conexión al reactivar el proxy.

El render de catálogo medido por este test ocurre en un proceso ya iniciado. **No representa un arranque frío completo de Android**. El proxy 503 tampoco representa modo avión ni un despertar real de Render. Para medir arranque de proceso, instalar después el mismo flavor `perf` con `lib/main.dart`, conservar su sesión sintética y medir `adb shell am start -W` junto a las marcas `upcx.performance`. Informar por separado tiempos de Android, primer frame y contenido de catálogo.

Al terminar, eliminar la instalación o los datos del paquete `perf` cuando ya no se necesite la sesión sintética; cerrar servidores y eliminar solo las bases temporales creadas por el banco. La instalación QA permanece intacta.

## Compilador Windows: procedimiento local observado

Durante la preparación del 3-nov-2026, el frontend Dart 3.13.3 de Windows sufrió accesos inválidos nativos antes de completar `kernel_snapshot_program`. No era una excepción Dart de la aplicación. El SDK ejecuta `dartaotruntime` y `frontend_server_aot.dart.snapshot`; pasar opciones de optimización JIT no desoptimiza ese compilador AOT.

La generación del kernel avanzó sin ese fallo al limitar la afinidad del proceso de trabajo y sus hijos al procesador lógico 16 de esta computadora y usar `--no-android-gradle-daemon`. Esta segunda opción importa: un daemon Gradle ya existente no hereda la afinidad del nuevo proceso y podría crear el frontend con otra máscara. La combinación produjo `app.dill` y el sello `kernel_snapshot_program` sin cambiar el SDK, el código de producto ni la configuración de optimización del perfil Android.

Es un procedimiento local observado, no un diagnóstico del hardware ni una corrección general de Dart. No copiar la máscara a otros equipos sin verificar sus procesadores disponibles; no cambiar la afinidad global de Android Studio, otros procesos Java ni aplicaciones personales. Las mediciones del teléfono siguen correspondiendo al modo `profile` normal. El éxito del kernel, por sí solo, tampoco acredita instalación ni resultados físicos: deben constar por separado en el JSON final y los registros del recorrido.

## Interpretar la evidencia

Los tiempos HTTP de este recorrido atraviesan USB y una API en la computadora. **No incluyen R2, Render, Lima–Ohio ni una conexión móvil real.** Los bytes, dimensiones, orientación y tiempos del plugin sí proceden del teléfono conectado. Comparar su preparación de fotos con datos del mismo dispositivo y modo; no con tiempos del emulador o del build debug.

La suspensión por HTTP 503 comprueba que la app conserva contenido de disco y ofrece recuperación, sin modificar Wi-Fi ni las conexiones personales del teléfono. Una prueba posterior con modo avión o con Render realmente suspendido debe registrarse con su propio contexto y autorización, sin reutilizar el resultado de esta simulación como evidencia de esas condiciones.

## Límites de publicación y chat

`five_photo_batch_ms` mide preparación, inspección de resultados y subida de las cinco parejas full/thumb, con dos trabajos como máximo. No contiene el `POST /listings`, el toque de **Publicar**, su estado visual ni la navegación de confirmación. No demuestra la meta «Publicar en menos de un segundo». Una medición posterior del POST con las cinco referencias ya subidas debe llamarse `publish_http_ms` y distinguirse de la latencia completa de la interfaz.

La clave histórica `optimistic_message_visible_ms` registra únicamente el tiempo hasta insertar `pending:` en `ConversationController`. Al interpretar resultados debe describirse como **inserción del modelo optimista**, no como aparición visual; el controlador se comprueba sin renderizar la pantalla del chat. `message_ack_ms` mide hasta la confirmación HTTP. Para acreditar la aparición visual del mensaje falta observar el primer frame del borrador optimista en ConversationScreen, con el teclado y la lista reales.

Estas limitaciones se conservan aunque el recorrido completo termine con salida 0: una aserción de modelo o una respuesta HTTP correcta no sustituye una medición del botón, la navegación o el frame visible.
