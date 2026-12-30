#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)"
app="dist/$version/KiteProxy.app"
dmg="dist/KiteProxy-$version-arm64.dmg"
codesign --verify --deep --strict "$app"
mkdir -p .build
stage="$(mktemp -d "$PWD/.build/installer.XXXXXX")"
ditto "$app" "$stage/KiteProxy.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname "KiteProxy $version" -srcfolder "$stage" -format UDZO -ov "$dmg"
hdiutil verify "$dmg"
shasum -a 256 "$dmg"
