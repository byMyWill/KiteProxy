#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
APP="${1:-dist/KiteProxy.app}"
codesign --verify --strict "$APP"
mkdir -p .build
/usr/bin/python3 -IBS Tests/test_bridge.py "$APP/Contents/Resources"
swiftc -swift-version 5 -module-cache-path "$PWD/.build/swift-cache" Sources/System.swift Tests/route.swift -o .build/check-routes
.build/check-routes
