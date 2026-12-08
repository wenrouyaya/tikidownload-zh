#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$ROOT/TikiDownload.xcodeproj"
PBX="$PROJECT/project.pbxproj"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/TikiDownload-241"
OUT="$ROOT/build-output"
mkdir -p "$OUT"

# Run the dependency-free Smart Turbo controller tests before invoking Xcode.
clang -std=c11 -Wall -Wextra -Werror \
  "$ROOT/TikiDownload/SmartHTTP.c" "$ROOT/Tests/smart_http_test.c" \
  -o "$OUT/smart_http_test"
"$OUT/smart_http_test"

# Verify the GoFile multipart stream reads the original file in bounded memory.
swiftc "$ROOT/TikiDownload/DirectUploadStreams.swift" "$ROOT/Tests/direct_upload_stream_test.swift" \
  -o "$OUT/direct_upload_stream_test"
"$OUT/direct_upload_stream_test"

[[ -d "$PROJECT" ]] || { echo "ERROR: No encuentro TikiDownload.xcodeproj"; exit 1; }
[[ -f "$ROOT/TikiDownload/BrowserView.swift" ]] || { echo "ERROR: Falta TikiDownload/BrowserView.swift"; exit 1; }

cp "$PBX" "$PBX.backup.$(date +%Y%m%d-%H%M%S)"

# Reparar referencia: el PBXBuildFile de BrowserView debe apuntar a B...06,
# no al producto TikiDownload.app (B...05).
python3 - "$PBX" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text()
wrong='A10000000000000000000005 /* BrowserView.swift in Sources */ = {isa = PBXBuildFile; fileRef = B10000000000000000000005 /* BrowserView.swift */; };'
right='A10000000000000000000005 /* BrowserView.swift in Sources */ = {isa = PBXBuildFile; fileRef = B10000000000000000000006 /* BrowserView.swift */; };'
if wrong in s:
    s=s.replace(wrong,right)
if right not in s:
    raise SystemExit("ERROR: No pude validar la referencia de BrowserView.swift")
if 'B10000000000000000000006 /* BrowserView.swift */' not in s:
    raise SystemExit("ERROR: No existe la referencia de archivo BrowserView.swift")
p.write_text(s)
print("OK: referencia de BrowserView.swift corregida y validada.")
PY

BASE="$HOME/Downloads/TIKIDOWLOAD"
for dep in .archive-dependency .torrent-dependency; do
  if [[ "$dep" == .archive-dependency ]]; then
    lib=libarchive.a; version=3.8.11; prepare_script="$ROOT/prepare_archive.sh"
  else
    lib=libtiki_torrent.a; version=2.0.14/3.5.10/1.86.0/4; prepare_script="$ROOT/prepare_torrent.sh"
  fi
  found=""
  candidates=("$ROOT/$dep/ios/lib/$lib")
  if [[ -d "$BASE" ]]; then
    while IFS= read -r candidate; do
      candidates+=("$candidate")
    done < <(find "$BASE" -type f -path "*/$dep/ios/lib/$lib" -print)
  fi
  for candidate in "${candidates[@]}"; do
    [[ -f "$candidate" ]] || continue
    prefix="$(dirname "$(dirname "$candidate")")"
    [[ -f "$prefix/.version" && "$(cat "$prefix/.version")" == "$version" ]] || continue
    if [[ "$dep" == .archive-dependency ]]; then
      [[ -f "$prefix/include/archive.h" && -f "$prefix/include/archive_entry.h" && -f "$prefix/COPYING" ]] || continue
    else
      [[ -f "$prefix/lib/libssl.a" && -f "$prefix/lib/libcrypto.a" && -f "$prefix/cacert.pem" && -d "$prefix/licenses" ]] || continue
    fi
    found="$(dirname "$prefix")"; break
  done
  if [[ -z "$found" ]]; then
    echo "No hay cache compatible de $dep; preparando dependencias..."
    if [[ -e "$ROOT/$dep" || -L "$ROOT/$dep" ]]; then
      mv "$ROOT/$dep" "$ROOT/$dep.backup.$(date +%Y%m%d-%H%M%S)"
    fi
    bash "$prepare_script"
    found="$ROOT/$dep"
  fi
  if [[ "$found" != "$ROOT/$dep" ]]; then
    if [[ -e "$ROOT/$dep" || -L "$ROOT/$dep" ]]; then
      mv "$ROOT/$dep" "$ROOT/$dep.backup.$(date +%Y%m%d-%H%M%S)"
    fi
    ln -s "$found" "$ROOT/$dep"
  fi
  echo "Reutilizando: $found"
done

echo "== Limpiando =="
xcodebuild -project "$PROJECT" -scheme TikiDownload -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO clean

echo "== Compilando =="
set -o pipefail
xcodebuild -project "$PROJECT" -scheme TikiDownload -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO build \
  2>&1 | tee "$OUT/TikiDownload_build.log"

APP="$DERIVED/Build/Products/Release-iphoneos/TikiDownload.app"
[[ -d "$APP" ]] || { echo "ERROR: No se generó TikiDownload.app"; exit 1; }

# Validar que iOS exponga Documents en la app Archivos.
cp "$ROOT/.archive-dependency/ios/COPYING" "$APP/libarchive-LICENSE.txt"
cp "$ROOT/.torrent-dependency/ios/cacert.pem" "$APP/torrent-cacert.pem"
cp -R "$ROOT/.torrent-dependency/ios/licenses" "$APP/TorrentLicenses"
PLIST="$APP/Info.plist"
 /usr/libexec/PlistBuddy -c "Set :UIFileSharingEnabled true" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :UIFileSharingEnabled bool true" "$PLIST"
 /usr/libexec/PlistBuddy -c "Set :LSSupportsOpeningDocumentsInPlace true" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :LSSupportsOpeningDocumentsInPlace bool true" "$PLIST"
echo "OK: File Sharing y apertura de Documents habilitados."

# Register .torrent and magnet import in the packaged application.
python3 - "$PLIST" <<'PYPLIST'
import plistlib,sys
p=sys.argv[1]
with open(p,"rb") as f: info=plistlib.load(f)
info["CFBundleDocumentTypes"] = info.get("CFBundleDocumentTypes",[]) + [{
    "CFBundleTypeName":"BitTorrent Metadata","CFBundleTypeRole":"Viewer",
    "LSHandlerRank":"Alternate","LSItemContentTypes":["org.bittorrent.torrent"]
}]
info["UTImportedTypeDeclarations"] = info.get("UTImportedTypeDeclarations",[]) + [{
    "UTTypeIdentifier":"org.bittorrent.torrent","UTTypeDescription":"BitTorrent metadata",
    "UTTypeConformsTo":["public.data"],
    "UTTypeTagSpecification":{"public.filename-extension":["torrent"],"public.mime-type":["application/x-bittorrent"]}
}]
info["CFBundleURLTypes"] = info.get("CFBundleURLTypes",[]) + [{
    "CFBundleURLName":"com.tiki.TikiDownload.magnet","CFBundleURLSchemes":["magnet"]
}]
with open(p,"wb") as f: plistlib.dump(info,f)
PYPLIST


EXT="$APP/PlugIns/TikiDownloadLiveActivity.appex"
[[ -d "$EXT" ]] || { echo "ERROR: falta la extensión Live Activity"; exit 1; }
/usr/libexec/PlistBuddy -c "Print :NSExtension:NSExtensionPointIdentifier" "$EXT/Info.plist" | grep -qx 'com.apple.widgetkit-extension'
/usr/libexec/PlistBuddy -c "Print :NSSupportsLiveActivities" "$APP/Info.plist" | grep -qx true
echo "OK: extensión Live Activity incluida y configurada."
rm -f "$OUT/TikiDownload_unsigned.ipa"
rm -rf "$OUT/Payload"
mkdir -p "$OUT/Payload"
cp -R "$APP" "$OUT/Payload/TikiDownload.app"
(cd "$OUT" && /usr/bin/zip -qry TikiDownload_unsigned.ipa Payload)
rm -rf "$OUT/Payload"

echo
echo "BUILD SUCCEEDED"
echo "IPA: $OUT/TikiDownload_unsigned.ipa"
echo "LOG: $OUT/TikiDownload_build.log"
echo "La IPA no está firmada; debes firmarla para instalarla en iPhone."
