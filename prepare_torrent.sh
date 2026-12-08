#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
CACHE="$ROOT/.torrent-dependency"
PREFIX="$CACHE/ios"
LT=2.0.14
SSL=3.5.10
BOOST=1.86.0
KEY="$LT/$SSL/$BOOST/4"
if [[ -f "$PREFIX/.version" && "$(cat "$PREFIX/.version")" == "$KEY" && -f "$PREFIX/lib/libtiki_torrent.a" && -f "$PREFIX/lib/libssl.a" && -f "$PREFIX/lib/libcrypto.a" && -f "$PREFIX/cacert.pem" ]]; then exit 0; fi
command -v cmake >/dev/null || { echo "Instala CMake: brew install cmake"; exit 1; }
mkdir -p "$CACHE" "$PREFIX/lib" "$PREFIX/licenses"
fetch() { curl --fail --location --retry 3 --proto '=https' "$1" -o "$2"; }
LT_SRC="$CACHE/libtorrent-$LT"
if [[ ! -f "$LT_SRC/CMakeLists.txt" ]]; then
    git clone --depth 1 --branch "v$LT" --recurse-submodules --shallow-submodules https://github.com/arvidn/libtorrent.git "$LT_SRC"
fi
[[ "$(git -C "$LT_SRC" rev-parse HEAD)" == "aab2a10e2f60d9eac78e885a696736d043527794" ]] || { echo "La versión de libtorrent no coincide"; exit 1; }
BOOST_DIR="$CACHE/boost_1_86_0"
if [[ ! -f "$BOOST_DIR/boost/version.hpp" ]]; then
    fetch "https://archives.boost.io/release/$BOOST/source/boost_1_86_0.tar.bz2" "$CACHE/boost.tar.bz2"
    printf "%s  %s\n" "1bed88e40401b2cb7a1f76d4bab499e352fa4d0c5f31c0dbae64e24d34d7513b" "$CACHE/boost.tar.bz2" | shasum -a 256 -c -
    tar -xjf "$CACHE/boost.tar.bz2" -C "$CACHE"
fi
SSL_SRC="$CACHE/openssl-$SSL"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
CLANG="$(xcrun --sdk iphoneos --find clang)"
[[ -d "$SDK" ]] || { echo "No se encuentra el SDK de iPhoneOS"; exit 1; }
printf '#include <sys/types.h>\n' | "$CLANG" -arch arm64 -isysroot "$SDK" -miphoneos-version-min=16.0 -x c -fsyntax-only -
SSL_OUT="$CACHE/openssl-ios-sdkfix"
SSL_BUILD="$CACHE/openssl-build-sdkfix"
if [[ ! -f "$SSL_OUT/lib/libssl.a" || ! -f "$SSL_OUT/lib/libcrypto.a" ]]; then
    if [[ ! -f "$SSL_SRC/Configure" ]]; then
        fetch "https://github.com/openssl/openssl/releases/download/openssl-$SSL/openssl-$SSL.tar.gz" "$CACHE/openssl.tar.gz"
        printf "%s  %s\n" "809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03" "$CACHE/openssl.tar.gz" | shasum -a 256 -c -
        tar -xzf "$CACHE/openssl.tar.gz" -C "$CACHE"
    fi
    mkdir -p "$SSL_BUILD"
    (cd "$SSL_BUILD"
        export IPHONEOS_DEPLOYMENT_TARGET=16.0
        export SDKROOT="$SDK"
        export CC="$CLANG"
        "$SSL_SRC/Configure" ios64-xcrun no-shared no-tests no-apps no-module no-dso no-asm --prefix="$SSL_OUT" --libdir=lib -isysroot "$SDK" -miphoneos-version-min=16.0
        make -j2
        make install_sw
    )
fi
cmake -S "$ROOT/TorrentNative" -B "$CACHE/build-sdkfix" \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$SDK" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_STANDARD=17 \
  -DLIBTORRENT_SOURCE="$LT_SRC" -DBoost_NO_BOOST_CMAKE=ON \
  -DBOOST_ROOT="$BOOST_DIR" -DBoost_INCLUDE_DIR="$BOOST_DIR" \
  -DOPENSSL_ROOT_DIR="$SSL_OUT" -DOPENSSL_USE_STATIC_LIBS=TRUE \
  -DOPENSSL_INCLUDE_DIR="$SSL_OUT/include" \
  -DOPENSSL_SSL_LIBRARY="$SSL_OUT/lib/libssl.a" \
  -DOPENSSL_CRYPTO_LIBRARY="$SSL_OUT/lib/libcrypto.a" \
  -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=BOTH -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=BOTH \
  -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=BOTH
cmake --build "$CACHE/build-sdkfix" --config Release --target tiki_torrent_bridge --parallel 2
BRIDGE="$(find "$CACHE/build-sdkfix" -name libtiki_torrent_bridge.a -type f -print -quit)"
RASTER="$(find "$CACHE/build-sdkfix" -name libtorrent-rasterbar.a -type f -print -quit)"
[[ -n "$BRIDGE" && -n "$RASTER" ]] || { echo "No se encontraron las bibliotecas estáticas de torrent"; exit 1; }
xcrun libtool -static -o "$PREFIX/lib/libtiki_torrent.a" "$BRIDGE" "$RASTER"
cp "$SSL_OUT/lib/libssl.a" "$SSL_OUT/lib/libcrypto.a" "$PREFIX/lib/"
cp "$LT_SRC/LICENSE" "$PREFIX/licenses/libtorrent.txt"
cp "$BOOST_DIR/LICENSE_1_0.txt" "$PREFIX/licenses/boost.txt"
cp "$SSL_SRC/LICENSE.txt" "$PREFIX/licenses/openssl.txt"
# Bundle public system roots for HTTPS trackers; no custom user certificates.
security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain > "$PREFIX/cacert.pem"
grep -q 'BEGIN CERTIFICATE' "$PREFIX/cacert.pem"
echo "$KEY" > "$PREFIX/.version"
