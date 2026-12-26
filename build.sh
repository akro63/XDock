#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="${1:-build}/XDock.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
./sparkle.sh
mkdir -p "$app/Contents/Frameworks"
ditto build/sparkle/Sparkle.framework "$app/Contents/Frameworks/Sparkle.framework"
cp build/sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"
cp LICENSE "$app/Contents/Resources/XDock-LICENSE.txt"
swiftc -swift-version 5 -O -F build/sparkle -framework Sparkle -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' main.swift Features.swift Windows.swift -o "$app/Contents/MacOS/XDock"
tmp=$(mktemp -d)
mkdir "$tmp/App.iconset"
swift Icon.swift "$tmp/App.iconset"
iconutil -c icns "$tmp/App.iconset" -o "$app/Contents/Resources/App.icns"

mkdir -p "$app/Contents/Helpers"
swiftc -O Recovery.swift -o "$app/Contents/Helpers/XDockRecovery"
identity="${XDOCK_SIGN_IDENTITY:--}"
codesign --force --timestamp=none --sign "$identity" "$app/Contents/Helpers/XDockRecovery"
codesign --force --timestamp=none --sign "$identity" "$app"
