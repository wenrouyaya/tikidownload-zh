# TikiDownload 1.7.31 — TikiTorrent

La base es 1.7.30, con Liquid Glass y TikiArchive. No se ha cambiado el motor HTTP,
la descarga por rangos, la recuperación, ni la Live Activity HTTP.

## Cómo usar
- Pestaña **Torrents** (cuarta pestaña).
- **Importar archivo .torrent**: escoge uno o varios archivos desde Archivos.
  No descarga el pequeño archivo .torrent como si fuera el contenido; lo utiliza
  para iniciar la descarga P2P real.
- También permite pegar un enlace magnet. En la IPA generada se registran los
  tipos .torrent y magnet para abrirlos desde otras apps, cuando iOS lo permita.
- Indicadores de bytes comprobados, porcentaje, velocidad de bajada/subida,
  peers, seeds y ETA. Pausar/reanudar y quitar de la lista sin borrar los datos.
- Salida local: Archivos > En mi iPhone > TikiDownload > Downloads > Torrents.
  Una carpeta por torrent. Esta ruta es independiente del destino HTTP
  configurable, para que el acceso a los datos y la reanudación sean estables.
- El motor inicia bajo demanda (no al abrir si no hay tareas). Límite de dos
  torrents activos, 80 conexiones globales.
  Se comparte información y piezas durante la descarga, con subida global
  limitada a 1 MiB/s; al completarse se detiene el torrent. El rendimiento
  depende del número de peers/seeds, NAT y conexión; no hay una velocidad garantizada.
- Guardado periódico de metadatos y puntos de reanudación. Si iOS termina el
  proceso antes de guardar un punto, libtorrent puede verificar nuevamente las
  piezas en disco al arrancar. No se garantiza una descarga ininterrumpida en
  segundo plano: iOS puede suspender el motor P2P. No se usa URLSession para P2P.
- Torrents v1/v2, DHT, trackers HTTP/HTTPS/UDP y conexiones cifradas según
  las capacidades de libtorrent. No se implementa I2P ni UPnP/NAT-PMP.
- Usa exclusivamente torrents cuyo contenido tengas derecho a descargar y compartir.

## Compilación
La primera compilación descarga y construye las dependencias para arm64:
libtorrent 2.0.14, Boost 1.86.0, OpenSSL 3.5.10 y libarchive (TikiArchive).
Se necesita conexión a Internet y CMake. Se reutilizan las bibliotecas locales
en compilaciones posteriores. La primera compilación puede tardar varios minutos
y ocupar espacio en el Mac; las fuentes no se empaquetan dentro de la IPA.

```bash
brew install cmake     # solo si todavía no tienes CMake
cd ~/Downloads/222
chmod +x build_tikidownload.sh
bash build_tikidownload.sh
```

Salida: build-output/TikiDownload_unsigned.ipa. Debes firmarla para instalarla.

## Alcance de prueba
El proyecto contiene una prueba local de transferencia P2P en TorrentNative/Smoke.cpp.
La compilación SwiftUI/Xcode y la ejecución en iPhone requieren macOS/Xcode y un
dispositivo. No se garantiza que la RAM permanezca en 80 MB mientras el motor P2P está activo.

Verificación realizada: compilación real de libtorrent 2.0.14 y del puente C++
en Linux, configuración CMake con Boost y OpenSSL y prueba offline aprobada:
importación de metadatos, rechazo de duplicado, órdenes de pausa/reanudación,
escritura de checkpoint y conservación íntegra del archivo al quitar la tarea.
La prueba de transferencia P2P local no se completó: el entorno de prueba
deniega la enumeración de interfaces y libtorrent no consiguió un puerto de
escucha. Tampoco se confirmó el final de una comprobación local completa.
Por tanto, la descarga final y reanudación real deben verificarse en iPhone.
