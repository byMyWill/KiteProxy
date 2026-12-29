#!/bin/bash
set -eu
cd "$(dirname "$0")"
OUT="${1:-$PWD/dist}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
CACHE="${BUILD_CACHE:-$PWD/.build}"
mkdir -p "$CACHE/Kite.iconset"
APP="$OUT/KiteProxy.app"
RES="$APP/Contents/Resources"
mkdir -p "$APP/Contents/MacOS" "$RES/vendor/yaml"
cp Info.plist "$APP/Contents/"
cp Sources/bridge.py "$RES/"
PYTHON="${PYTHON:-$HOME/.local/bin/python3}"
if ! test -x "$PYTHON"; then PYTHON="$(command -v python3)"; fi
"$PYTHON" - "$RES/vendor/yaml" <<'PY'
import sys, yaml, pathlib, shutil, importlib.metadata
p=pathlib.Path(sys.argv[1])
for f in pathlib.Path(yaml.__file__).parent.glob('*.py'):shutil.copy(f,p)
d=importlib.metadata.distribution('PyYAML')
f=next(f for f in d.files if f.name=='LICENSE')
shutil.copy(d.locate_file(f),p/'LICENSE')
PY
swiftc -swift-version 5 -module-cache-path "$CACHE/swift-cache" Icon.swift -o "$CACHE/icon"
"$CACHE/icon" "$CACHE/Kite.iconset"
/usr/bin/python3 -IBS pack_icon.py "$CACHE/Kite.iconset" "$RES/KiteProxy.icns"
swiftc -swift-version 5 -module-cache-path "$CACHE/swift-cache" Sources/*.swift -o "$APP/Contents/MacOS/KiteProxy"
plutil -lint "$APP/Contents/Info.plist"
codesign --force -s - "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "$APP"
