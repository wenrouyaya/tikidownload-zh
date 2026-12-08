<h1 align="center">TikiDownload</h1>

<p align="center">
  <b>Advanced Download Manager &amp; TikiArchive for iOS</b><br>
  Descarga, administra, recupera, transfiere y extrae archivos de gran tamaño directamente desde el iPhone.
</p>

<p align="center">
  <a href="https://github.com/tikipro7/TikiDownload/releases/latest"><img src="https://img.shields.io/badge/Download-.ipa-FFD60A?style=for-the-badge&logo=apple&logoColor=black" alt="Download .ipa"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-2.4.1-blue?style=flat-square" alt="Version 2.4.1">
  <img src="https://img.shields.io/badge/iOS-17%2B-black?style=flat-square&logo=apple" alt="iOS 17+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-orange?style=flat-square&logo=swift" alt="SwiftUI">
</p>

---

[English](#english) · [Español](#español)

## English

**TikiDownload** is an advanced download manager for iOS, developed in Swift, SwiftUI, and native Apple technologies. Its goal is to provide a comprehensive platform for downloading, managing, recovering, transferring, and extracting large files directly from an iPhone.

The project has evolved from a multithreaded download manager into a file management platform with an adaptive HTTP engine, segmented recovery, direct transfers to hosting services, and a large compressed-archive extraction system.

### 1. Advanced HTTP Download Engine

A download engine designed to make use of the available bandwidth and adapt to each server's behavior.

- Adaptive concurrency with an initial configuration of up to 16 connections.
- Dynamic concurrency reduction: 16 → 8 → 4 → 2 → 1.
- Evaluation of real speed and active connections.
- Selection of the best-performing configuration.
- Independent performance profiles for each server.
- Dynamic balancing between simultaneous downloads.
- Support for HTTP Range and segmented transfers.
- Validation of HTTP 206 and Content-Range responses.
- Measurement of speed, progress, and estimated time.
- Smoothing of fluctuations in the speedometer.
- Download recovery after interruptions.
- Handling of HTTP 429 errors and respect for Retry-After.

The goal is to prevent a momentary drop in speed from causing unnecessary connection reductions or complete restarts.

### 2. Large File Download Management

Designed to manage files of tens and hundreds of gigabytes.

- Management of multiple simultaneous downloads.
- Independent progress tracking for each file.
- Segmented processing.
- Progressive writing to storage.
- Temporary file management.
- Segment assembly through block-based operations.
- Size and order validation.
- Preservation of recoverable segments.
- Protection against duplicate assemblies.
- Available storage management.

### 3. Smart Recovery System

A recovery system designed to prevent progress loss when a download is interrupted.

- Persistence of recovery metadata.
- Unique identifiers for each download.
- Tracking of completed segments.
- ETag and resource size validation.
- Recovery of individual segments.
- Independent retries.
- Preservation of valid partial data.
- Recovery after closing and reopening the application.
- Reconciliation between physical files and JSON records.
- Exportable technical diagnostics.

The architecture seeks to recover only the pending segments, without unnecessarily downloading an entire file again.

### 4. Storage Guard

An intelligent preventive storage management system.

- Periodic monitoring of available space.
- Estimation of the space still needed for downloads.
- Estimation of additional space for assembly.
- Calculation of the estimated space at completion.
- Preventive pausing when less than 512 MiB remains free.
- Protection during file extraction.
- Segment preservation when there is not enough space.
- Controlled cleanup of temporary files after verifying the results.
- Preservation of the original compressed files.

### 5. Direct Upload System

A system for direct transfers to external hosting services.

Services integrated in the development line:

- GoFile.
- Buzzheavier.
- DropDrive.

Features:

- Direct reading of the original file.
- Progressive transmission through streams.
- No need to duplicate complete files inside the application.
- Multipart transfers when the protocol requires them.
- Limited memory use.
- Progress and speed control.
- Error and cancellation handling.
- Preservation of the original file.
- Temporary segment cleanup.

The system uses each provider's specific transfer mechanisms.

### 6. TikiArchive — Large-Stream Extraction

A new extraction system integrated into TikiDownload, inspired by desktop tools such as Keka.

Supported formats:

- ZIP.
- RAR.
- 7Z.
- Files split into multiple volumes.

Features:

- Direct reading from device storage.
- Progressive block-based extraction.
- Support for large files.
- 64-bit counters.
- Multipart file processing.
- Sequential volume reading.
- No need to first copy the complete archive into the application container.
- Preservation of the original files.
- Available space control.
- Protection against unsafe extraction paths.
- Detection of reading and extraction errors.

The architecture is designed to work with files of 50, 100 GB, or more, depending on the available space, format, and device capabilities.

### 7. Integrated Web Browser

An integrated browser based on WKWebView.

- Web browsing.
- Multiple tabs.
- Navigation controls.
- Detection of downloadable links.
- Integration with the download manager.
- Cookie and session header management.
- Referer and User-Agent.
- Opening links and files.
- Integration with hosting services.

### 8. Torrent Download Engine

A torrent download management system.

- Connection and peer management.
- Turbo configuration of up to 250 maximum connections.
- Segment management.
- Storage control.
- File assembly and verification.
- Management of multiple tasks.

Actual performance depends on the available peers, trackers, network, and device restrictions.

### 9. Live Activities & Dynamic Island

Integration with ActivityKit and WidgetKit.

- Download progress on the lock screen.
- Visual indicator in the Dynamic Island.
- Download percentage.
- Current speed.
- Received and total size.
- Estimated remaining time.
- Number of active connections.
- Pause, recovery, and completion status.
- Persistent identifiers for each download.
- Update control to avoid repetitive notifications.

### 10. Performance & Memory Optimization

Resource optimization for prolonged transfers.

- Reduction of unnecessary SwiftUI updates.
- RAM monitoring.
- Block-based processing.
- Progressive writing.
- Temporary file limits.
- Reduction of file copies.
- Graphics and speedometer optimization.
- Separation between network processing and the interface.
- Concurrent operation control.

### 11. Modern iOS Interface

A native interface with Liquid Glass design.

- Dark, light, and automatic appearance.
- Customizable accent colors.
- Download cards.
- Speed charts.
- Circular progress indicators.
- Storage panel.
- RAM monitor.
- Recovery center.
- File manager.
- Upload center.
- Extraction panel.
- Integrated navigation.

### 12. Development Environment

Main technologies:

- Swift.
- SwiftUI.
- URLSession.
- WebKit.
- ActivityKit.
- WidgetKit.
- Swift Concurrency.
- Foundation.
- libarchive.
- Xcode.
- ARM64 architecture.

Development environment: macOS and a Mac with Apple Silicon.

### Development Status

TikiDownload 2.4.0 represents the evolution of the original architecture toward an integrated platform for downloads, transfers, and file extraction.

**Development status:** active.

The new recovery, direct transfer, and TikiArchive features require build validation and prolonged testing on iOS devices before they can be considered fully verified.

**Developer:** Tiki  
**Repository:** https://github.com/tikipro7/TikiDownload

**Project Vision:** Build a high-performance native iOS download manager capable of handling massive files, adaptive network transfers, persistent recovery, direct cloud uploads and large-scale archive extraction without unnecessary storage duplication.

---

## Español

**TikiDownload** es un gestor avanzado de descargas para iOS, desarrollado en Swift, SwiftUI y tecnologías nativas de Apple. Su objetivo es ofrecer una plataforma integral para descargar, administrar, recuperar, transferir y extraer archivos de gran tamaño directamente desde el iPhone.

El proyecto ha evolucionado desde un gestor de descargas multihilo hasta una plataforma de administración de archivos con motor HTTP adaptativo, recuperación segmentada, transferencias directas a servicios de alojamiento y un sistema de extracción de archivos comprimidos de gran tamaño.

## 1. Advanced HTTP Download Engine

Motor de descargas diseñado para aprovechar el ancho de banda disponible y adaptarse al comportamiento de cada servidor.

- Concurrencia adaptativa con configuración inicial de hasta 16 conexiones.
- Reducción dinámica de concurrencia: 16 → 8 → 4 → 2 → 1.
- Evaluación de velocidad real y conexiones activas.
- Selección de la configuración de mejor rendimiento.
- Perfiles de rendimiento independientes por servidor.
- Balanceo dinámico entre descargas simultáneas.
- Soporte para HTTP Range y transferencias segmentadas.
- Validación de respuestas HTTP 206 y Content-Range.
- Medición de velocidad, progreso y tiempo estimado.
- Suavizado de fluctuaciones en el velocímetro.
- Recuperación de conexiones ante interrupciones.
- Control de errores HTTP 429 y respeto de Retry-After.

El objetivo es evitar que una caída momentánea de velocidad provoque reducciones innecesarias de conexiones o reinicios completos.

## 2. Large File Download Management

Diseñado para administrar archivos de decenas y cientos de gigabytes.

- Administración de múltiples descargas simultáneas.
- Gestión independiente del progreso de cada archivo.
- Procesamiento por segmentos.
- Escritura progresiva en almacenamiento.
- Control de archivos temporales.
- Ensamblado de segmentos mediante operaciones por bloques.
- Validación de tamaño y orden.
- Conservación de segmentos recuperables.
- Protección contra ensamblados duplicados.
- Gestión de almacenamiento disponible.

## 3. Smart Recovery System

Sistema de recuperación destinado a evitar la pérdida de progreso cuando una descarga se interrumpe.

- Persistencia de metadatos de recuperación.
- Identificadores únicos por descarga.
- Registro de segmentos completados.
- Validación de ETag y tamaño del recurso.
- Recuperación individual de segmentos.
- Reintentos independientes.
- Conservación de datos parciales válidos.
- Recuperación después de cerrar y volver a abrir la aplicación.
- Reconciliación entre archivos físicos y registros JSON.
- Diagnósticos técnicos exportables.

La arquitectura busca recuperar únicamente los segmentos pendientes, sin volver a descargar innecesariamente un archivo completo.

## 4. Storage Guard

Sistema inteligente de administración preventiva del almacenamiento.

- Monitorización periódica del espacio disponible.
- Estimación del espacio pendiente de descarga.
- Estimación de espacio adicional para ensamblado.
- Cálculo del espacio estimado al finalizar.
- Pausa preventiva cuando quedan menos de 512 MiB libres.
- Protección durante la extracción de archivos.
- Conservación de segmentos cuando no existe espacio suficiente.
- Limpieza controlada de temporales después de verificar los resultados.
- Conservación de archivos comprimidos originales.

## 5. Direct Upload System

Sistema de transferencia directa a servicios externos de alojamiento.

Servicios integrados en la línea de desarrollo:

- GoFile.
- Buzzheavier.
- DropDrive.

Características:

- Lectura directa del archivo original.
- Transmisión progresiva mediante streams.
- Sin necesidad de duplicar archivos completos dentro de la aplicación.
- Transferencias multipart cuando el protocolo lo requiere.
- Uso limitado de memoria.
- Control de progreso y velocidad.
- Gestión de errores y cancelaciones.
- Conservación del archivo original.
- Limpieza de segmentos temporales.

El sistema utiliza los mecanismos de transferencia específicos de cada proveedor.

## 6. TikiArchive — Large-Stream Extraction

Nuevo sistema de extracción integrado en TikiDownload, inspirado en herramientas de escritorio como Keka.

Formatos contemplados:

- ZIP.
- RAR.
- 7Z.
- Archivos divididos en múltiples volúmenes.

Características:

- Lectura directa desde el almacenamiento del dispositivo.
- Extracción progresiva por bloques.
- Soporte para archivos de gran tamaño.
- Contadores de 64 bits.
- Procesamiento de archivos multipart.
- Lectura secuencial de volúmenes.
- Sin necesidad de copiar previamente el comprimido completo al contenedor de la aplicación.
- Conservación de los archivos originales.
- Control de espacio disponible.
- Protección ante rutas de extracción inseguras.
- Detección de errores de lectura y extracción.

La arquitectura está diseñada para trabajar con archivos de 50, 100 GB o más, dependiendo del espacio disponible, el formato y las capacidades del dispositivo.

## 7. Integrated Web Browser

Navegador integrado basado en WKWebView.

- Navegación web.
- Múltiples pestañas.
- Controles de navegación.
- Detección de enlaces descargables.
- Integración con el gestor de descargas.
- Gestión de cookies y encabezados de sesión.
- Referer y User-Agent.
- Apertura de enlaces y archivos.
- Integración con servicios de alojamiento.

## 8. Torrent Download Engine

Sistema de administración de descargas torrent.

- Gestión de conexiones y peers.
- Configuración Turbo de hasta 250 conexiones máximas.
- Administración de segmentos.
- Control de almacenamiento.
- Ensamblado y verificación de archivos.
- Gestión de múltiples tareas.

El rendimiento efectivo depende de los peers disponibles, los trackers, la red y las restricciones del dispositivo.

## 9. Live Activities & Dynamic Island

Integración con ActivityKit y WidgetKit.

- Progreso de descargas en pantalla bloqueada.
- Indicador visual en Dynamic Island.
- Porcentaje de descarga.
- Velocidad actual.
- Tamaño recibido y total.
- Tiempo restante estimado.
- Número de conexiones activas.
- Estado de pausa, recuperación y finalización.
- Identificadores persistentes por descarga.
- Control de actualizaciones para evitar notificaciones repetitivas.

## 10. Performance & Memory Optimization

Optimización de recursos para transferencias prolongadas.

- Reducción de actualizaciones innecesarias de SwiftUI.
- Monitorización de memoria RAM.
- Procesamiento por bloques.
- Escritura progresiva.
- Limitación de temporales.
- Reducción de copias de archivos.
- Optimización de gráficos y velocímetro.
- Separación entre procesamiento de red e interfaz.
- Control de operaciones concurrentes.

## 11. Modern iOS Interface

Interfaz nativa con diseño Liquid Glass.

- Apariencia oscura, clara y automática.
- Acentos de color personalizables.
- Tarjetas de descarga.
- Gráficas de velocidad.
- Indicadores circulares de progreso.
- Panel de almacenamiento.
- Monitor de RAM.
- Centro de recuperación.
- Administrador de archivos.
- Centro de subidas.
- Panel de extracción.
- Navegación integrada.

## 12. Development Environment

Tecnologías principales:

- Swift.
- SwiftUI.
- URLSession.
- WebKit.
- ActivityKit.
- WidgetKit.
- Swift Concurrency.
- Foundation.
- libarchive.
- Xcode.
- Arquitectura ARM64.

Entorno de desarrollo: macOS y Mac con Apple Silicon.

## Development Status

TikiDownload 2.4.0 representa la evolución de la arquitectura original hacia una plataforma integrada de descargas, transferencias y extracción de archivos.

**Estado de desarrollo:** activo.

Las nuevas funciones de recuperación, transferencia directa y TikiArchive requieren validación de compilación y pruebas prolongadas en dispositivos iOS antes de considerarse completamente verificadas.

**Developer:** Tiki  
**Repository:** https://github.com/tikipro7/TikiDownload

**Project Vision:** Build a high-performance native iOS download manager capable of handling massive files, adaptive network transfers, persistent recovery, direct cloud uploads and large-scale archive extraction without unnecessary storage duplication.

---

**Instagram:** [@t_i_k_i_o_k](https://instagram.com/t_i_k_i_o_k)
**X:** [@t_i_k_i_o_k](https://x.com/t_i_k_i_o_k)

© 2026 Tiki. Todos los derechos reservados. All rights reserved.
