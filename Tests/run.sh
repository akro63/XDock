#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./sparkle.sh
out=$(mktemp -d "$PWD/build/tests.XXXXXXXX")
sed '/^let app = NSApplication.shared/,$d' main.swift > "$out/main.swift"
echo 'let agent = Agent()' >> "$out/main.swift"
cat Tests/Layout.swift >> "$out/main.swift"
swiftc -swift-version 5 -F build/sparkle -framework Sparkle -Xlinker -rpath -Xlinker "$PWD/build/sparkle" "$out/main.swift" Features.swift Windows.swift -o "$out/XDockLayoutTests"
"$out/XDockLayoutTests"
