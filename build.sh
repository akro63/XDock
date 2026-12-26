#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="${1:-build}/XDock.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
swiftc -swift-version 5 -O main.swift -o "$app/Contents/MacOS/XDock"
tmp=$(mktemp -d)
mkdir "$tmp/App.iconset"
swift Icon.swift "$tmp/App.iconset"
iconutil -c icns "$tmp/App.iconset" -o "$app/Contents/Resources/App.icns"

codesign --force --sign - "$app"
