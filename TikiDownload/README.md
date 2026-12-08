
## v1.5.4 — nombres originales y control HTTP 429
- Recupera el nombre del archivo desde `Content-Disposition` (`filename*` y `filename`) y `URLResponse.suggestedFilename`.
- Si el servidor entrega una URL UUID pero MIME conocido, agrega una extensión coherente (ZIP, 7z, RAR o PDF).
- Conserva el nombre sugerido antes de ensamblar segmentos y al guardar descargas de una sola conexión.
- Si un segmento recibe HTTP 429, cancela las otras conexiones, limpia segmentos parciales y reintenta con una sola conexión tras espera exponencial / `Retry-After`.
- Limita los reintentos automáticos a cuatro; si persiste el 429, muestra el motivo sin marcar completado.
- La comprobación de firma ZIP usa ahora el nombre final, no la extensión temporal `.download`.

## v1.7.25
Expanded Dynamic Island: centered metrics, compact ring, middle truncation and inset progress bar. Download engine unchanged.


v2.3.3 — DropDrive Direct Upload
- DropDrive lee el archivo original mediante una URL security-scoped; no crea una copia completa dentro de TikiDownload.
- El picker usa apertura in-place (`asCopy: false`).
- Para cargas multipart, prepara un solo segmento temporal a la vez en Caches y lo elimina tras subirlo.
- Las lecturas de segmentos se coordinan con NSFileCoordinator.
- El original se conserva siempre. Mantén TikiDownload abierta: si iOS termina la app, vuelve a seleccionar el archivo para reintentar.
- GoFile y Buzzheavier conservan su staging actual.


v2.3.4 — Smart Turbo Global Best Guard
- Smart Turbo compara cada nivel con la mejor velocidad global observada, no con el nivel anterior.
- Una reducción requiere al menos 95% de la mejor velocidad; una subida requiere al menos 3% de mejora.
- Pruebas de 15 s; evita aceptar reducciones sucesivas que acumulen pérdidas y devuelvan la descarga a KB/s.
- Si un nivel pierde rendimiento, vuelve al último nivel ganador. Arranca hasta 16 hilos y se adapta al servidor.
- HTTP 429 reduce a la mitad y vuelve a medir desde ese nivel, conservando segmentos sanos.
- El cooldown de error se aplica solo al rango afectado; los otros segmentos siguen rellenando conexiones.
- Agrupa respuestas 429 simultáneas para evitar reducciones múltiples por una ráfaga de errores.
- La UI distingue hilos activos y objetivo, por ejemplo 3/4, durante el drenaje/reintento.


v2.3.5 — Smart Turbo Active-Window Fix
- Smart Turbo now samples sustained throughput when fewer requests are in flight than the configured ceiling; it no longer requires active == target.
- The controller waits while old requests are draining above a reduced target, then samples the effective in-flight level.
- Sampling tolerates small changes in in-flight request count and restarts only after a material change.
- Measurement windows increased from 15 s to 20 s to reduce decisions based on short CDN bursts.
- Speed display uses a 10 s rolling window instead of 5 s to reduce 24 MB/s → 3 MB/s flicker.
- UI wording clarifies active requests versus the configured target.
- HTTP 429 behavior, range retry isolation, pause/recovery, uploads and Storage Guard remain unchanged.


## v2.3.6 — Visual Polish
Se renueva la interfaz principal, el panel de descargas, las tarjetas de transferencia, el monitor de almacenamiento y el apartado de subidas. Se añaden filtros de actividad, gráfica de velocidad reciente y navegación inferior compacta. Se mantienen intactos los motores de transferencia y la lógica de recuperación.


## v2.3.7 — Direct Cloud Upload

- Buzzheavier uploads the original security-scoped file with a raw HTTP PUT using `URLSessionUploadTask(fromFile:)`; no full-file copy is created.
- GoFile uploads the original file as `multipart/form-data` through a bounded-memory composite `InputStream`; the MIME prefix, original file stream, and suffix are sent sequentially without staging a second full-size file.
- DropDrive retains its existing direct-source upload and one-part-at-a-time staging only where its API requires chunk files.
- The document picker now opens files in place (`asCopy: false`) for all three providers.
- `NSFileCoordinator` remains active for the duration of Buzzheavier and GoFile reads, and the security-scoped access is released only after completion or failure.
- Direct uploads use a foreground ephemeral URLSession. Keep TikiDownload open during the upload; if iOS terminates the app, reselect the original file to retry.
- Legacy staged uploads from earlier versions remain retryable when their staged file still exists.
- Added `DirectUploadStreams.swift` and a native test validating the exact multipart bytes, computed Content-Length, and preservation of the original file.


## TikiArchive 2.4.0 — Large-Stream
El extractor lee los archivos fuente desde sus ubicaciones originales y transmite los datos a disco en bloques. Los conjuntos numerados ya no se concatenan a un archivo temporal completo. El control de espacio suma el tamaño declarado de las entradas y conserva 512 MiB libres. No hay un límite artificial de 100 GB; el límite práctico es el almacenamiento disponible y el método de compresión. Mantén la app en primer plano: iOS puede suspender una extracción larga en segundo plano. La extracción interrumpida no se reanuda por entrada.


## TikiArchive 2.4.0 — Large-Stream
La extracción de archivos fuente y partes numeradas se realiza en streaming. No se crea una copia completa del comprimido ni se concatenan partes en un archivo temporal. El control de espacio suma el tamaño declarado de las entradas y conserva 512 MiB libres. No hay un límite artificial de 100 GB; el límite práctico es el almacenamiento disponible y el método de compresión. Mantén la app en primer plano: iOS puede suspender una extracción larga en segundo plano. La extracción interrumpida no se reanuda por entrada.
