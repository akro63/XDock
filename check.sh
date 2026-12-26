#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
plutil -lint Info.plist
bash -n build.sh
bash -n release.sh
./build.sh
app=build/XDock.app
test -x "$app/Contents/MacOS/XDock"
test -s "$app/Contents/Resources/App.icns"
codesign --verify --strict --verbose=2 "$app"
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = io.github.akro63.XDock
echo "XDock build checks passed."
