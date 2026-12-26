#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
id=io.github.akro63.XDock
app=${1:-build/XDock.app}
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
number=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
sign=("$PWD/build/sparkle/bin/sign_update" --account "$id")
[[ "$(build/sparkle/bin/generate_keys --account "$id" -p)" == "$(plutil -extract SUPublicEDKey raw "$app/Contents/Info.plist")" ]]
codesign --verify --deep --strict "$app"
out=$(mktemp -d "$PWD/build/feed.XXXXXXXX")
zip="XDock-$version.zip"
ditto -c -k --norsrc --keepParent "$app" "$out/$zip"
sig=$("${sign[@]}" -p "$out/$zip")
"${sign[@]}" --verify "$out/$zip" "$sig"
cat > "$out/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
<channel>
<title>XDock</title>
<sparkle:bundleIdentifier>$id</sparkle:bundleIdentifier>
<item>
<title>XDock $version</title>
<pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
<sparkle:version>$number</sparkle:version>
<sparkle:shortVersionString>$version</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion>
<enclosure url="https://github.com/akro63/XDock/releases/download/v$version/$zip" sparkle:edSignature="$sig" length="$(stat -f %z "$out/$zip")" type="application/octet-stream"/>
</item>
</channel>
</rss>
XML
"${sign[@]}" "$out/appcast.xml"
"${sign[@]}" --verify "$out/appcast.xml"
cp "$out/appcast.xml" appcast.xml
cp "$out/$zip" build/
(cd build && shasum -a 256 XDock.pkg "$zip" > SHA256SUMS)
