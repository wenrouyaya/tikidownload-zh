# TikiDownload 2.3.8 — Direct Archive Read

## Cambios
- ZIP, RAR y 7Z se leen desde sus archivos originales mediante NSFileCoordinator y acceso de ámbito de seguridad.
- La extracción multipart abre las partes originales directamente; no crea una segunda copia completa del conjunto comprimido.
- Añadido soporte de detección y extracción para conjuntos 7Z numerados (`.7z.001`, `.7z.002`, ...).
- El botón Importar pasa a llamarse Añadir archivos para dejar claro que registra referencias a los originales, no los copia.
- Los archivos originales se conservan.
- La extracción sigue escribiendo el contenido descomprimido en el destino; ese espacio no se puede evitar.
- Los conjuntos de partes numeradas no estándar requieren indicar el total de volúmenes para evitar extraer antes de que termine la descarga.

## Uso con tres partes de 50 GB
1. Espera a que terminen las tres descargas.
2. Abre Archivos comprimidos y ensamblado.
3. Pulsa Añadir archivos y selecciona las tres partes juntas, o analiza la carpeta Downloads si ya están ahí.
4. Comprueba que aparezca un único conjunto con las tres partes y sin aviso de partes faltantes.
5. Pulsa Extraer.

Para archivos `.zip.001` / `.7z.001` se usa lectura directa multipart. Para `.part1.rar` / `.part2.rar` se usa lectura directa de volúmenes RAR. Los archivos con extensiones genéricas `.001` sin identificación de formato se tratan como partes crudas y requieren ensamblado temporal.

## Seguridad de almacenamiento
- No se duplican los archivos comprimidos de entrada.
- Se usa un directorio temporal para el contenido extraído y se mueve al destino al completar.
- Storage Guard supervisa el espacio libre y puede detener la operación si falta espacio.
- La carpeta temporal se elimina al cancelar o fallar.

## Validación realizada
- Swift parser: todos los archivos Swift del proyecto.
- C syntax: `ArchiveBridge.c`.
- Detección de nombres multipart ZIP/RAR/7Z con pruebas de patrones.
- Integridad del ZIP del proyecto.
- La compilación completa para iOS y la prueba en dispositivo quedan pendientes de Xcode en macOS.
