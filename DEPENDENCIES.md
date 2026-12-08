# Dependencias nativas

TikiDownload usa estas dependencias nativas, compiladas como bibliotecas estáticas para iOS:

| Dependencia | Versión |
| --- | --- |
| libarchive | 3.8.11 |
| libtorrent | 2.0.14 |
| Boost | 1.86.0 |
| OpenSSL | 3.5.10 |

## Requisitos

Se necesita CMake para prepararlas:

```sh
brew install cmake
```

## Preparación automática

`prepare_archive.sh` descarga y compila libarchive en `.archive-dependency/ios`.

`prepare_torrent.sh` descarga y compila libtorrent, Boost y OpenSSL en `.torrent-dependency/ios`.

`build_tikidownload.sh` reutiliza una caché compatible si ya existe localmente o en `~/Downloads/TIKIDOWLOAD`. Si falta alguna dependencia, llama automáticamente al script de preparación correspondiente antes de compilar la app.

Las licencias de las dependencias se copian dentro de la app durante el build.
