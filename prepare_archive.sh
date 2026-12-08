#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
VERSION=3.8.11
CACHE="$ROOT/.archive-dependency"
PREFIX="$CACHE/ios"
if [[ -f "$PREFIX/lib/libarchive.a" && -f "$PREFIX/include/archive.h" && -f "$PREFIX/COPYING" && -f "$PREFIX/.version" && "$(cat "$PREFIX/.version")" == "$VERSION" ]]; then
  exit 0
fi
mkdir -p "$CACHE"
if ! command -v cmake >/dev/null; then
  echo "Instala CMake antes de compilar: brew install cmake"
  exit 1
fi
SOURCE="$CACHE/libarchive-$VERSION"
if [[ ! -f "$SOURCE/CMakeLists.txt" ]]; then
  curl --fail --location --retry 3 --proto '=https' "https://github.com/libarchive/libarchive/releases/download/v$VERSION/libarchive-$VERSION.tar.gz" -o "$CACHE/source.tar.gz"
  tar -xzf "$CACHE/source.tar.gz" -C "$CACHE"
fi
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
cmake -S "$SOURCE" -B "$CACHE/build" \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DBUILD_SHARED_LIBS=OFF -DENABLE_TEST=OFF -DENABLE_TAR=OFF \
  -DENABLE_CPIO=OFF -DENABLE_CAT=OFF -DENABLE_UNZIP=OFF \
  -DENABLE_OPENSSL=OFF -DENABLE_MBEDTLS=OFF -DENABLE_NETTLE=OFF \
  -DENABLE_LIBXML2=OFF -DENABLE_EXPAT=OFF -DENABLE_LZMA=OFF \
  -DENABLE_ZSTD=OFF -DENABLE_LZ4=OFF -DENABLE_BZip2=OFF \
  -DENABLE_ICONV=OFF -DENABLE_ACL=OFF -DENABLE_XATTR=OFF \
  -DENABLE_ZLIB=ON -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
  -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
cmake --build "$CACHE/build" --config Release --target archive_static --parallel "$(sysctl -n hw.ncpu)"
mkdir -p "$PREFIX/lib" "$PREFIX/include"
LIB="$(find "$CACHE/build" -name libarchive.a -type f -print -quit)"
[[ -n "$LIB" ]] || { echo "No se encontró libarchive.a"; exit 1; }
cp "$LIB" "$PREFIX/lib/libarchive.a"
cp "$SOURCE/libarchive/archive.h" "$SOURCE/libarchive/archive_entry.h" "$PREFIX/include/"
cp "$SOURCE/COPYING" "$PREFIX/COPYING"
echo "$VERSION" > "$PREFIX/.version"
