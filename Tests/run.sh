#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:-dist/0.2.0/KiteProxy.app}"
codesign --verify --deep --strict "$APP"
mkdir -p .build
"${PYTHON:-.venv/bin/python3}" -B Tests/test_bridge.py
swiftc -swift-version 5 -module-cache-path "$PWD/.build/swift-cache" Sources/System.swift Tests/route.swift -o .build/check-routes
.build/check-routes
"$APP/Contents/MacOS/KiteBridge" --self-test | tail -1
