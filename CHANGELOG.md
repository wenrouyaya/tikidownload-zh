# TikiDownload — proyecto corregido

## Corrección de compilación
Se corrigió `project.pbxproj`: la entrada `BrowserView.swift in Sources` apuntaba por error a la referencia del producto `TikiDownload.app` (B...05), en vez de apuntar al archivo `BrowserView.swift` (B...06). Por eso Swift no veía `BrowserStore` aunque el archivo existiera y apareciera en el grupo del proyecto.

## Compilar sin abrir Xcode
En Terminal:
```bash
cd ~/Downloads/TikiDownload
chmod +x build_tikidownload.sh
./build_tikidownload.sh
```
El script valida/repara la referencia, limpia, compila Release para iPhone y empaqueta una IPA sin firma en `build-output/TikiDownload_unsigned.ipa`. El log queda en `build-output/TikiDownload_build.log`.

## Características incluidas en el código fuente
- Navegador WKWebView con pestañas, atrás/adelante y pop-ups como pestañas nuevas.
- Gestor de descargas.
- Intenta dividir archivos en cuatro solicitudes HTTP Range cuando el servidor admite rangos.
- Comprueba las respuestas parciales y el tamaño final.

## Límites conocidos
- No se ha ejecutado Xcode en este entorno; la compilación debe confirmarse en tu Mac.
- Los cuatro segmentos requieren que el servidor soporte HTTP Range y responda 206. No todos los servidores lo hacen.
- La integración de cookies/sesión de WKWebView con las descargas no está implementada completamente; algunos sitios con login o tokens pueden fallar.
- La IPA se genera sin firma; necesita firma para instalarse en iPhone.


## Icono de aplicación
Se agregó `Assets.xcassets/AppIcon.appiconset` con el icono 1024x1024 y la configuración `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`. El asset catalog se compila automáticamente en el bundle iOS.


## v1.3 — Minimal Liquid Glass
- Interfaz minimalista con fondos azul noche y brillos discretos.
- Superficies con `.glassEffect` nativo en iOS 26+.
- Fallback con `ultraThinMaterial` y borde translúcido para iOS 16–25.
- Navegador con barra de dirección, controles y pestañas con estilo Liquid Glass.
- Icono minimalista de descarga en vidrio líquido, sin texto.

Compilar con `./build_tikidownload.sh` como en versiones anteriores.


## TikiDownload v1.4 — Ajustes y corrección de descargas

### Personalización
- Ajustes accesibles desde el engrane del encabezado.
- Idioma español/inglés para la interfaz principal.
- Colores azul, morado, verde, naranja y rosa.
- Apariencia oscuro, claro o automática.
- Preferencias guardadas en UserDefaults.

### Corrección del archivo temporal
- `URLSessionDownloadDelegate` mueve el archivo temporal a `Documents/Downloads/.incoming` dentro de `didFinishDownloadingTo`, antes de que iOS elimine la URL temporal.
- Después procesa el archivo conservado y lo mueve a su destino final o a su segmento.
- Al unir segmentos, elimina cada parte después de copiarla para reducir el pico de almacenamiento.
- Configura cuatro conexiones por host y un tiempo de recurso extendido para transferencias grandes.
- Las solicitudes de rangos piden `Accept-Encoding: identity` para que los bytes coincidan con los rangos solicitados.

### Limitaciones que deben probarse en dispositivo
- La descarga en cuatro segmentos requiere que el servidor soporte `Accept-Ranges: bytes` y responda HTTP 206 correctamente.
- Para un archivo de 63 GB, el dispositivo debe tener espacio libre suficiente para los segmentos y el archivo final durante la unión. La disponibilidad real depende del almacenamiento libre.
- iOS administra la ejecución en segundo plano; no se garantiza que la red siga activa en cualquier circunstancia.
- La transferencia de cookies/autorización del navegador al gestor de descargas no está implementada de forma completa; algunos sitios con sesión o tokens pueden requerir trabajo adicional.
- El proyecto pasó análisis sintáctico Swift (`swiftc -frontend -parse`) en los archivos fuente, pero no se ha compilado con Xcode ni probado en iPhone desde este entorno.


## v1.4.1 — validación estricta de respuestas
- Rechaza respuestas MIME HTML/XHTML como si fueran archivos.
- Para descargas segmentadas exige HTTP 206, Content-Range exacto (inicio-fin-total) y longitud exacta por segmento.
- Para descarga normal exige HTTP 200, MIME no HTML y tamaño anunciado coincidente.
- Las páginas de bloqueo/login/error de unos KB ahora fallan con motivo en lugar de marcarse completadas.
- Nota: sitios que requieran cookies, sesión o tokens deberán pasar esos encabezados desde el navegador; esta validación no añade autenticación automática.
- También inspecciona el prefijo del archivo para detectar HTML aunque el servidor declare incorrectamente un MIME binario.


## v1.5 — Guardar directamente en Archivos
- Ajustes incorpora selector de carpeta mediante el explorador nativo de Archivos de iOS.
- El usuario elige una carpeta de destino; TikiDownload crea dentro una subcarpeta `TikiDownload` (o usa directamente una carpeta ya llamada así).
- Se conserva el acceso mediante bookmark de seguridad para recordar la ubicación tras cerrar y volver a abrir la app.
- Las nuevas descargas y los segmentos/archivos finales se guardan en esa ubicación; los temporales de URLSession se copian primero al área privada y luego se mueven al destino autorizado.
- Para archivos `.zip`, valida la firma `PK` del archivo (o del primer segmento) y rechaza respuestas que no sean ZIP.
- El tamaño solo se puede contrastar contra la longitud que informe el servidor. Si el servidor informa 3 KB para un archivo que esperas de 67 GB, la app no puede deducir por sí sola los 67 GB: hace falta que el enlace entregue metadatos auténticos o permitir introducir un tamaño esperado manualmente.

### Configurar carpeta
Abre Ajustes → Carpeta de descargas → Elegir carpeta en Archivos. Selecciona `En mi iPhone` o una carpeta de iCloud Drive. La app creará `TikiDownload` dentro de la ubicación elegida.


## v1.5.1 — Sesión del navegador en descargas
- Cuando WebKit detecta una respuesta de descarga que no puede mostrar, exporta cookies de la sesión, Referer y User-Agent.
- El gestor aplica solo cookies cuyo dominio coincide con el host de la URL de descarga.
- Los encabezados se utilizan tanto en la consulta HEAD como en las solicitudes de descarga de uno o cuatro segmentos.
- Esto ayuda con descargas protegidas por sesión, pero no puede resolver enlaces vencidos, DRM, tokens generados por JavaScript o servicios que impidan descargas externas.
- Si se pega manualmente una URL en vez de iniciar la descarga desde la página abierta, no se dispone automáticamente de las cookies de esa pestaña.

Compilar con `./build_tikidownload.sh`. Verificar en Xcode/iPhone antes de usar con archivos grandes.


## v1.5.3 — Progreso estable, velocidad y tiempo restante
- El progreso de cuatro segmentos suma el último total recibido de cada tarea activa; antes solo sumaba el callback que acababa de llegar y por eso el contador podía retroceder.
- Al terminar un segmento, sus bytes pasan del contador de tarea activa al tamaño del segmento guardado, evitando doble conteo o saltos.
- La velocidad se calcula con muestras del total agregado y se suaviza para reducir fluctuaciones.
- La interfaz muestra velocidad actual y tiempo restante estimado mientras descarga.
- El porcentaje y bytes descargados se mantienen monótonos durante la sesión.
- ETA/velocidad son estimaciones; varían con la red y el servidor. La prueba final debe hacerse en dispositivo.

- Al completar la unión, la velocidad se limpia y el tiempo restante pasa a cero.


## v1.5.5 — Carpeta automática en Archivos
- Elimina el selector de carpetas que estaba fallando.
- Crea `Documents/Downloads` automáticamente al iniciar la app.
- Guarda las descargas en `Documents/Downloads`.
- Habilita `UIFileSharingEnabled` y `LSSupportsOpeningDocumentsInPlace` para mostrar los documentos de la app en Archivos.
- Ruta esperada: Archivos > En mi iPhone > TikiDownload > Downloads.
- Las descargas antiguas en una carpeta externa no se mueven automáticamente.


## v1.7.2 — almacenamiento y limpieza de caché
- Ajustes incorpora el tamaño de caché temporal y el botón Limpiar caché.
- La limpieza elimina únicamente `Downloads/.incoming` y segmentos ocultos `.part`; conserva los archivos finales, el historial y metadatos.
- La limpieza se desactiva mientras haya descargas activas o preparación de enlaces.
- Se vuelve a crear `Documents/Downloads` automáticamente al iniciar el gestor.
- El tamaño mostrado corresponde a temporales reconocidos, no al total de Documentos y Datos de iOS.

Nota: el selector de Archivos no es necesario; la carpeta está dentro del contenedor Documents y debe aparecer en Archivos con UIFileSharingEnabled y LSSupportsOpeningDocumentsInPlace.


## v1.7.3 — carpeta automática y selector manual
- Al iniciar y al volver a la pantalla, se crea/revalida Documents/Downloads.
- Ajustes incluye selector nativo de carpetas mediante el selector de Archivos.
- La carpeta seleccionada se conserva mediante bookmark de seguridad de iOS.
- Se puede volver al destino predeterminado sin perder los archivos ya guardados en la otra carpeta.
- Mantiene UIFileSharingEnabled y LSSupportsOpeningDocumentsInPlace en Debug y Release para exponer Documents en Archivos.


## v1.7.3.1 — corrección de compilación
- Eliminada la declaración duplicada de `ensureDownloadsFolder()`; se conserva la versión que respeta la carpeta seleccionada y el destino predeterminado.
- Evita crear WKWebView en el argumento predeterminado del inicializador de BrowserTab, eliminando la advertencia de aislamiento de actor.


## v1.7.3.2 — BrowserView compile fix
- BrowserTab initializer now configures `self.webView` after resolving the optional argument, avoiding optional-member compiler errors.
- Removed an unused parent-tab binding warning without changing the parent-tab existence check.


## v1.7.3.3 — abrir archivos
- Se añadió acción Abrir para cada descarga completada.
- Usa el visor Quick Look nativo de iOS para formatos compatibles.
- Se mantiene la acción Compartir.
- Los formatos no compatibles con Quick Look pueden no previsualizarse; se pueden compartir/abrir desde Archivos con una app compatible.


## v1.7.3.4 — abrir carpeta dentro de TikiDownload
- El botón Abrir carpeta muestra el contenido real de la carpeta de destino.
- Lista archivos/subcarpetas, muestra tamaños y permite previsualizar formatos compatibles con Quick Look.
- Incluye recarga manual. iOS no ofrece una URL universal para abrir directamente una carpeta arbitraria en Archivos.


## v1.7.3.5 — selector de carpeta corregido
- Mantiene activo el permiso de acceso a la carpeta seleccionada durante su uso.
- Comprueba que la carpeta seleccionada sea escribible antes de guardarla como destino.
- Persiste el bookmark de la carpeta y restaura el acceso en próximos inicios.
- Muestra confirmación o el error exacto después de pulsar Open en el selector de iOS.


## v1.7.4 — selector de conexiones
- Ajustes permite elegir Automático, 1, 2, 4 u 8 hilos por descarga.
- La selección se persiste entre aperturas.
- Automático usa cuatro conexiones cuando el servidor anuncia byte ranges; de lo contrario usa una.
- El gestor permite hasta ocho conexiones por host; el servidor y el modo elegido determinan las conexiones efectivas.
- Ante HTTP 429 se conserva el fallback existente a una conexión con espera exponencial y Retry-After.
- Se expone el número de conexiones configuradas por descarga al estado observable del gestor.

Nota técnica: la negociación inicial todavía depende del encabezado Accept-Ranges del servidor; la validación real de cada segmento (HTTP 206 y Content-Range exacto) sigue siendo la autoridad final. Si el servidor anuncia rangos incorrectamente, la descarga fallará con diagnóstico en vez de aceptar datos corruptos.


## v1.7.5 — perfil automático de rendimiento
- El modo Automático escala por tamaño: 1 conexión para archivos menores de 16 MiB; 2 desde 16 MiB; 4 desde 128 MiB; 8 desde 1 GiB.
- La paralelización solo se activa si HEAD anuncia `Accept-Ranges: bytes`; cada segmento sigue validando HTTP 206, Content-Range exacto y tamaño real.
- El modo manual 1/2/4/8 conserva la elección, siempre sujeto a soporte de rangos del servidor.
- HTTP 429 mantiene la bajada a una conexión y el backoff/Retry-After para evitar agravar el bloqueo.
- Se evita abrir conexiones innecesarias en archivos pequeños. No se intenta saltar autenticación, cuotas, límites ni controles del servidor.

Limitación: el rendimiento real también depende del CDN, velocidad de origen, Wi‑Fi, almacenamiento y política del host. No se puede garantizar que más hilos aceleren todos los servidores.


## v1.7.6 — finalización transaccional y recuperación al reiniciar
- La unión de segmentos ahora escribe primero en un archivo oculto `.UUID.assembling`.
- Los segmentos `.partN` se conservan hasta que el ensamblado alcanza exactamente el tamaño esperado.
- El archivo final aparece mediante un movimiento atómico dentro de la carpeta de destino; nunca se deja un archivo final parcial con el nombre definitivo.
- Al iniciar, se reconcilian descargas cuyo archivo final ya existe y tiene el tamaño esperado, aunque el cierre haya ocurrido antes de actualizar `downloads.json`.
- Si el cierre ocurrió después de vaciar el archivo de ensamblado pero antes del movimiento final, se promueve el temporal solo cuando su tamaño coincide exactamente.
- Los temporales incompletos se eliminan; los segmentos válidos se conservan.

La comprobación de tamaño confirma que todos los bytes esperados están presentes, pero no sustituye una verificación criptográfica contra un hash publicado por el servidor. La compilación y las pruebas en dispositivo siguen pendientes.


## v1.7.7 — notificaciones de descarga
- Solicita permiso de notificaciones al iniciar la primera descarga.
- Publica notificaciones locales con nombre, porcentaje, bytes recibidos/esperados, velocidad y ETA.
- Actualiza el aviso aproximadamente cada 10–20 segundos para limitar ruido.
- Publica avisos de finalización verificada y de error.
- Al pausar o eliminar una descarga retira su aviso de progreso.

Limitación de iOS: las notificaciones locales son instantáneas en el Centro de notificaciones; iOS no ofrece una notificación persistente que se edite continuamente como Android. La frecuencia de actualización depende de cuándo iOS entregue callbacks de URLSession en segundo plano. Para una experiencia verdaderamente dinámica en pantalla bloqueada/Dynamic Island se requiere una extensión WidgetKit con ActivityKit (Live Activity); no está incluida en esta versión.


## v1.7.8 — corrección de texto de notificaciones
- Corrige interpolaciones Swift que se estaban escapando como texto literal en el título/cuerpo de las notificaciones.
- Ahora se evalúan el porcentaje, bytes descargados, tamaño total, velocidad y tiempo restante.
- Corrige también las interpolaciones de mensajes de recuperación y ensamblado afectadas por el mismo escape.
- Conserva el motor de descarga, selector de hilos, recuperación y notificaciones de la 1.7.7.


## v1.7.9 — HTTP 429 y versión visible
- El chequeo HEAD ahora detecta HTTP 429 directamente y entra al mismo gestor de espera/reintento, en vez de iniciar inmediatamente una descarga GET.
- Respeta Retry-After como tiempo mínimo, con backoff exponencial de respaldo.
- Durante el periodo de espera muestra el estado de servidor ocupado y reduce el siguiente intento a una conexión.
- Conserva los segmentos temporales ya recibidos durante la espera; el reintento monohilo no los ensambla, pero tampoco los borra en el acto.
- Se actualizan CFBundleShortVersionString (MARKETING_VERSION) a 1.7.9 y CFBundleVersion a 179 para que iOS muestre el número correcto.
- Ajustes muestra explícitamente TikiDownload · v1.7.9 (179).

Nota: al instalar sobre una compilación previa, iOS puede conservar datos y ajustes si el Bundle Identifier y la firma coinciden. Si la firma cambia, puede ser necesario reinstalar; realiza copia de tus descargas antes.


## v1.7.10 — presentación de notificaciones en primer plano
- Se registra TikiDownloadAppDelegate como UIApplicationDelegate y UNUserNotificationCenterDelegate.
- Se asigna UNUserNotificationCenter.current().delegate al iniciar.
- willPresent permite banner, lista, sonido y badge cuando la app está abierta.
- Se incrementa MARKETING_VERSION a 1.7.10 y CURRENT_PROJECT_VERSION a 1710 en Debug y Release.
- Ajustes muestra la versión 1.7.10 (1710).

Si el usuario negó previamente el permiso, debe habilitarlo en Ajustes de iOS > Notificaciones > TikiDownload. iOS controla la frecuencia y presentación de avisos; las notificaciones locales no son una Live Activity persistente.


## v1.7.11 — HTTP 429 visible y reintento con cuenta regresiva
- El estado deja de parecer un error definitivo: muestra servidor ocupado y reintento automático con una conexión.
- Cuenta regresiva visible en el elemento de descarga.
- Publica una notificación explicando que el servidor limitó solicitudes y cuándo se reintentará.
- Respeta Retry-After como espera mínima y usa backoff exponencial cuando el servidor no lo indica.
- Conserva los segmentos paralelos ya recibidos durante la espera; el reintento monohilo reinicia el contador visible porque no puede mezclar rangos paralelos con un stream completo.
- Actualiza MARKETING_VERSION a 1.7.11 y CURRENT_PROJECT_VERSION a 1711; Ajustes muestra la versión nueva.

Compilación y prueba en dispositivo pendientes.


## v1.7.12 — indicador de hilos por descarga
- La tarjeta de cada descarga muestra el número de hilos/conexiones activas reportado por el motor.
- Las notificaciones de progreso incluyen el número de hilos.
- Durante recuperación HTTP 429 se indica “1 hilo” mientras espera/reintenta.
- No se modificó la lógica de segmentación, reintentos, ensamblado ni verificación; solo presentación del contador.
- Versión de app 1.7.12, build 1712.

Nota iOS: una notificación local estándar no admite una barra de progreso gráfica dinámica. Para mostrarla en pantalla bloqueada/Dynamic Island hace falta una Live Activity con ActivityKit y una extensión WidgetKit; esta actualización no simula esa capacidad. La barra de progreso sí permanece en la tarjeta dentro de la app.


## v1.7.13 — Live Activity persistente
- Añade una extensión WidgetKit con ActivityKit para Live Activity en pantalla bloqueada y Dynamic Island.
- Una actividad por descarga con porcentaje, barra, bytes, velocidad, ETA, hilos y estado.
- Actualiza la Live Activity desde el progreso agregado de los segmentos.
- Al recibir HTTP 429 actualiza el estado de la actividad en vez de generar avisos de progreso repetidos.
- Desactiva los banners repetitivos de progreso; conserva avisos de finalización y error.
- Habilita NSSupportsLiveActivities y eleva la app a 1.7.13 (1713).

Requisitos: iOS 16.2 o posterior, Live Activities permitidas en Ajustes. Las actividades están sujetas a límites de actualización y duración de iOS. La compilación real debe validarse en Xcode; este entorno no dispone de Xcode/iOS SDK.


## v1.7.14 — fallback seguro cuando Content-Range no coincide
- Si un servidor/CDN responde HTTP distinto de 206 a una petición segmentada, cancela los demás segmentos y cambia automáticamente a una descarga de un solo hilo.
- Si Content-Range no coincide exactamente con el rango solicitado, rechaza esa respuesta y cambia a un solo hilo; nunca ensambla bytes con offsets dudosos.
- Marca el servidor como incompatible con rangos para esa descarga y mantiene 1 hilo en los siguientes reintentos.
- Limpia los fragmentos paralelos no confiables antes de empezar el stream completo. El progreso visible vuelve a cero porque no se puede afirmar que esos fragmentos sean contiguos ni reutilizables.
- Conserva la validación estricta de HTML, firma ZIP, tamaño total y verificación final.
- Versión de aplicación 1.7.14, build 1714.

Limitación: el fallback seguro reinicia la transferencia desde cero en un solo flujo. No recupera automáticamente los 900 MB previos porque, tras un Content-Range incorrecto, no se puede demostrar que correspondan a offsets válidos del archivo.


## v1.7.15 — corrección de configuración Xcode / Live Activity
- Corrige `INFOPLIST_KEY_NSExtension`: Xcode esperaba un valor escalar y encontraba un diccionario.
- Usa la clave de generación jerárquica `INFOPLIST_KEY_NSExtension_NSExtensionPointIdentifier` para declarar `com.apple.widgetkit-extension`.
- Actualiza la versión a 1.7.15 (build 1715).
- No modifica la lógica de descarga de v1.7.14.



## v1.7.16 — corrección de compilación de Live Activities
- Corrige el error Swift: las propiedades almacenadas no pueden llevar `@available`.
- El registro de actividades usa almacenamiento `Any`; el acceso se convierte de forma segura a `Activity<TikiDownloadAttributes>` dentro de métodos protegidos con disponibilidad iOS 16.2.
- Mantiene Live Activities en iOS compatibles y evita que la app falle al compilar con deployment target iOS 16.0.
- Versión 1.7.16, build 1716.


## v1.7.17 — Live Activity más legible y actualizada
- Live Activity muestra porcentaje con dos decimales para que 23.8 MB de 14.8 GB no aparezca como 0%.
- Barra lineal ampliada en pantalla bloqueada y visible también en Dynamic Island expandida.
- Incluye tamaño recibido/total, velocidad, ETA y cantidad de hilos.
- Actualizaciones de ActivityKit limitadas a una cada 2.5 s para evitar saturar/coalescer el sistema; actualizaciones de estado pueden enviarse inmediatamente.
- Elimina la doble llamada de actualización que se hacía desde el progreso agregado.
- Versión 1.7.17, build 1717.

Nota: iOS decide cuándo renderizar las actualizaciones de Live Activities y puede agruparlas o retrasarlas; no se puede garantizar una actualización visual en cada callback de red.


## v1.7.18 — actividad persistente y eliminación de banners de progreso
- Elimina las notificaciones locales repetidas de progreso; el progreso ya no genera banners de UNUserNotificationCenter.
- Cada descarga usa un identificador estable en los atributos de ActivityKit.
- Recupera las Live Activities existentes al iniciar la app y las vuelve a asociar con la descarga correspondiente.
- Evita crear una segunda actividad si ya existe una para esa descarga.
- Mantiene el diseño de pantalla bloqueada y Dynamic Island, con bytes, porcentaje, velocidad, ETA e hilos.
- Requiere iOS 16.2 o posterior y que las Actividades en directo estén permitidas.
- Versión 1.7.18, build 1718.


## v1.7.19 — adaptive threads and 429 recovery
- Auto mode uses up to 4 parallel connections for files >=16 MiB rather than opening 8 by default.
- Manual 8-thread mode remains available, but is capped at 4 in this conservative build to avoid worsening CDN throttling.
- On first HTTP 429, waits using Retry-After/exponential backoff and re-probes the server before resuming with at most 2 threads.
- On repeated HTTP 429, reduces to 1 thread; it no longer permanently forces a single-stream retry after the first 429.
- Clears the retry counter after verified completion.
- Background URLSession transfer behavior is unchanged; iOS may suspend app-side progress callbacks while the app is backgrounded, so Live Activity refresh is best-effort and OS-throttled.
- Version 1.7.19, build 1719.


## v1.7.20 — una sola actividad, sin banners de reintento/error
- Los reintentos HTTP 429 ya no crean notificaciones emergentes: actualizan el estado de la Live Activity existente.
- Los fallos de descarga dejan de crear banners nuevos; el estado de error se refleja en la actividad y en el historial dentro de la app.
- Al completar y verificar, se finaliza la Live Activity y se conserva un único aviso de finalización.
- El progreso de bytes sigue actualizándose en ActivityKit; iOS decide la frecuencia visual y puede limitarla.
- Versión 1.7.20, build 1720.

## 1.7.24 — Finalization Fix
Private staging in Application Support, synchronous move with copy fallback, diagnostic source/destination checks, cache cleanup blocked while tasks exist, and staged files retained on final move failure. No changes to pause or thread policy. Retained staging files are not automatically recovered.

## v1.7.25
Expanded Dynamic Island: centered metrics, compact ring, middle truncation and inset progress bar. Download engine unchanged.
