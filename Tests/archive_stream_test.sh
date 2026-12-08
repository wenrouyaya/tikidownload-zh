#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/input" "$TMP/out" "$TMP/real/safe" "$TMP/real/unsafe" "$TMP/real/linktest"
ln -s "$TMP/real" "$TMP/alias"
python3 - "$TMP" <<'PY'
import os,sys,zipfile
root=sys.argv[1]
with zipfile.ZipFile(root+'/sample.zip','w',compression=zipfile.ZIP_DEFLATED) as z:
    z.writestr('folder/readme.txt','TikiArchive direct multipart stream test\n'*100)
    z.writestr('payload.bin',bytes(range(256))*4096)
data=open(root+'/sample.zip','rb').read()
cut1=len(data)//3; cut2=(len(data)*2)//3
for i,chunk in enumerate((data[:cut1],data[cut1:cut2],data[cut2:]),1):
    open(f'{root}/sample.{i:03d}','wb').write(chunk)
PY
"${CC:-clang}" -D_XOPEN_SOURCE=700 -D_POSIX_C_SOURCE=200809L -D_FILE_OFFSET_BITS=64 -std=c11 -Wall -Wextra -Werror -I"$ROOT/TikiDownload" \
  "$ROOT/TikiDownload/ArchiveBridge.c" "$ROOT/Tests/archive_stream_test.c" \
  $(pkg-config --cflags --libs libarchive) -o "$TMP/archive_stream_test"
"$TMP/archive_stream_test" "$TMP/out" "$TMP/sample.001" "$TMP/sample.002" "$TMP/sample.003"
[[ -f "$TMP/out/folder/readme.txt" ]]
[[ -f "$TMP/out/payload.bin" ]]
python3 - "$TMP" <<'PY'
import hashlib,sys
root=sys.argv[1]
with open(root+'/out/payload.bin','rb') as f: out=f.read()
assert len(out)==256*4096
assert out==bytes(range(256))*4096
print('multipart ZIP streamed directly from 3 original parts; output verified')
PY

# Simulate /var -> /private/var on iOS; the trusted staging path must work.
"$TMP/archive_stream_test" "$TMP/alias/safe" "$TMP/sample.zip"
cmp "$TMP/out/payload.bin" "$TMP/real/safe/payload.bin"
python3 - "$TMP" <<'PYTEST'
import sys,zipfile,stat
root=sys.argv[1]
with zipfile.ZipFile(root+'/unsafe.zip','w') as z:
    z.writestr('../escaped.txt','must not escape')
with zipfile.ZipFile(root+'/link.zip','w') as z:
    info=zipfile.ZipInfo('evil')
    info.create_system=3
    info.external_attr=(stat.S_IFLNK|0o777)<<16
    z.writestr(info,'../escaped.txt')
PYTEST
if "$TMP/archive_stream_test" "$TMP/alias/unsafe" "$TMP/unsafe.zip"; then exit 1; fi
if "$TMP/archive_stream_test" "$TMP/alias/linktest" "$TMP/link.zip"; then exit 1; fi
[[ ! -e "$TMP/real/escaped.txt" && ! -e "$TMP/real/linktest/evil" ]]
echo "Canonical staging alias accepted; traversal and archive symlinks rejected."
