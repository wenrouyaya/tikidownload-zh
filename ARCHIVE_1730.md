# TikiDownload 1.7.30 — TikiArchive + Liquid Glass

Base: 1.7.29, conservando el motor HTTP, pausa/reanudación, Live Activity,
recuperación, monitor de memoria y el identificador de la aplicación.

## Compilar (Mac)
La primera compilación necesita CMake (si no está disponible, `brew install cmake`)
y acceso a GitHub para obtener libarchive 3.8.11. El script compila una biblioteca
estática arm64 para iPhone; no instala software automáticamente. Después reutiliza
la dependencia local. Ejecuta:
```bash
cd ~/Downloads/222
chmod +x build_tikidownload.sh
bash build_tikidownload.sh
```
IPA sin firmar en build-output/TikiDownload_unsigned.ipa.

## TikiArchive
- Pestaña Archivos: importar archivos desde Archivos o analizar la carpeta de destino.
- ZIP y RAR independientes: extraer uno o varios.
- Conjuntos reconocidos: .part01.rar, .rar/.r00, .z01/.zip, .zip.001,
  .rar.001 y fragmentos binarios .001/.002. Los fragmentos binarios se concatenan,
  no se descomprimen.
- Manual: seleccionar, confirmar el número total real de volúmenes y procesar.
- Automático (desactivado por defecto): al terminar la cola HTTP, intenta extraer
  los nuevos ZIP/RAR independientes y ZIP divididos con volumen final.
- Para otros conjuntos, abre la acción del grupo e indica el total, después
  selecciona Automático al completar; se conserva el plan hasta que lleguen todas
  las partes descargadas. Las partes importadas se procesan manualmente.
- Contraseña opcional para extracción manual según soporte del motor.
  RAR cifrado y algunos formatos sólidos/especiales pueden no estar soportados.
- Los originales se conservan, el resultado se publica en una ubicación única
  después de que el motor termine sin error. El ZIP debe tener directorio final.
  Se rechazan rutas inseguras, enlaces y entradas especiales.
- Extracción en una tarea de utilidad, de una en una, progreso en bytes escritos
  y entradas, botón cancelar. El espacio de salida es adicional al de los originales.
  El motor puede usar memoria adicional para diccionarios de compresión. iOS puede
  suspender el proceso cuando la app pasa a segundo plano; no se garantiza la
  extracción en segundo plano ni la recuperación de extracciones interrumpidas.
- Torrents no incluidos: se mantienen fuera de este cambio para no alterar el motor HTTP.

## Diseño
Liquid Glass nativo en iOS 26+, material translúcido para versiones anteriores,
bordes con reflejo, gradientes de fondo reforzados, navegación en tres secciones,
colores configurables y tema claro/oscuro/sistema.

## Verificación
Pruebas del puente C en Linux con libarchive del sistema: ZIP normal, ZIP dividido
(z01...zip), ZIP partido en bytes (.001...), comparación binaria del resultado,
rechazo de ZIP sin directorio final, rutas ../ y enlaces simbólicos. No se realizó
compilación Xcode/iOS ni prueba RAR real en este entorno. Probar antes de usar
archivos grandes: ZIP chico, conjunto multipartes conocido y luego RAR.
