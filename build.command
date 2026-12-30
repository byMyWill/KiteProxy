#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
test "$(uname -m)" = arm64 || { echo "Apple Silicon required"; exit 1; }
OUT="${1:-$PWD/dist/0.2.0}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
CACHE="${BUILD_CACHE:-$PWD/.build}"
mkdir -p "$CACHE/Kite.iconset"
PYTHON="${PYTHON:-$PWD/.venv/bin/python3}"
export PYINSTALLER_CONFIG_DIR="$CACHE/pyinstaller"
APP="$OUT/KiteProxy.app"
BIN="$APP/Contents/MacOS"
RES="$APP/Contents/Resources"
mkdir -p "$BIN" "$RES/Licenses"
cp Info.plist "$APP/Contents/"

fetch() {
    if ! test -f "$1"; then
        curl -q --fail --location --retry 3 --proto '=https' "$2" -o "$1.part"
        mv "$1.part" "$1"
    fi
    echo "$3  $1" | shasum -a 256 -c -
}
fetch "$CACHE/mihomo.gz" https://github.com/MetaCubeX/mihomo/releases/download/v1.19.36/mihomo-darwin-arm64-v1.19.36.gz 49ef7ee8877093f645c1c3b233af7846411591fca2c02c95e9626ae558536acb
fetch "$CACHE/Mihomo-LICENSE" https://raw.githubusercontent.com/MetaCubeX/mihomo/v1.19.36/LICENSE 3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986
gzip -dc "$CACHE/mihomo.gz" > "$BIN/mihomo"
chmod 755 "$BIN/mihomo"
codesign --force --sign - "$BIN/mihomo"
cp "$CACHE/Mihomo-LICENSE" "$RES/Licenses/Mihomo.txt"
echo 'Mihomo v1.19.36 — https://github.com/MetaCubeX/mihomo/tree/v1.19.36' > "$RES/Licenses/Sources.txt"
"$PYTHON" - "$RES/Licenses" <<'PY'
import sys, pathlib, shutil, importlib.metadata, contextlib
dest=pathlib.Path(sys.argv[1])
for name in ['PyYAML','certifi','PyInstaller']:
    dist=importlib.metadata.distribution(name)
    f=next(f for f in dist.files if f.name in ('LICENSE','COPYING.txt'))
    shutil.copy(dist.locate_file(f), dest/(name+'.txt'))
with (dest/'Python.txt').open('w') as out, contextlib.redirect_stdout(out):
    license._Printer__setup()
    print(*license._Printer__lines, sep='\n')
PY
"$PYTHON" -m PyInstaller --noconfirm --log-level WARN --onefile --name KiteBridge \
    --specpath "$CACHE" --workpath "$CACHE/work" --distpath "$BIN" Sources/bridge.py
swiftc -swift-version 5 -module-cache-path "$CACHE/swift-cache" Icon.swift -o "$CACHE/icon"
"$CACHE/icon" "$CACHE/Kite.iconset"
"$PYTHON" -IBS pack_icon.py "$CACHE/Kite.iconset" "$RES/KiteProxy.icns"
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$CACHE/swift-cache" Sources/*.swift -o "$BIN/KiteProxy"
plutil -lint "$APP/Contents/Info.plist"
codesign --force -s - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
echo "$APP"
