#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build docs/screenshots
swiftc -swift-version 5 -module-cache-path "${BUILD_CACHE:-$PWD/.build}/swift-cache" Sources/{Model,System,View}.swift Tools/Screenshots.swift -o .build/render
.build/render "$PWD/docs/screenshots"
