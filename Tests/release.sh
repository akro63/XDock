#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
archive="XDock-$version.zip"
id=$(plutil -extract CFBundleIdentifier raw Info.plist)
tmp=$(mktemp -d "$PWD/build/verify.XXXXXXXX")
python3 - "$archive" <<'PY'
import os, plistlib, sys, xml.etree.ElementTree as ET
with open("Info.plist","rb") as f:
    app = plistlib.load(f)
feed = ET.parse("appcast.xml").find("channel")
item = feed.find("item")
ns = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
checks = [(feed.findtext(ns+"bundleIdentifier"),"CFBundleIdentifier"),
          (item.findtext(ns+"version"),"CFBundleVersion"),
          (item.findtext(ns+"shortVersionString"),"CFBundleShortVersionString"),
          (item.findtext(ns+"minimumSystemVersion"),"LSMinimumSystemVersion")]
for actual,key in checks:
    if actual != app[key]:
        sys.exit("Feed mismatch: "+key)
url = "https://github.com/akro63/XDock/releases/download/v"+app["CFBundleShortVersionString"]+"/"+sys.argv[1]
file = item.find("enclosure")
if file.get("url") != url or int(file.get("length")) != os.stat("build/"+sys.argv[1]).st_size:
    sys.exit("Invalid release URL or ZIP length")
with open("build/SHA256SUMS") as f:
    if sorted(line.split()[1] for line in f) != sorted(["XDock.pkg",sys.argv[1]]):
        sys.exit("Unexpected checksum manifest")
PY
(cd build && shasum -a 256 -c SHA256SUMS)
sign=(build/sparkle/bin/sign_update --account "$id" --verify)
[[ "$(build/sparkle/bin/generate_keys --account "$id" -p)" == "$(plutil -extract SUPublicEDKey raw Info.plist)" ]]
"${sign[@]}" appcast.xml
sig=$(xmllint --xpath 'string(//enclosure/@*[local-name()="edSignature"])' appcast.xml)
"${sign[@]}" "build/$archive" "$sig"
pkgutil --expand-full build/XDock.pkg "$tmp/pkg"
ditto -x -k "build/$archive" "$tmp/zip"
for app in "$tmp/pkg/Core.pkg/Payload/XDock.app" "$tmp/zip/XDock.app"; do
  bash Tests/identity.sh "$app"
  codesign --verify --deep --strict "$app"
  cmp Info.plist "$app/Contents/Info.plist"
  for binary in MacOS/XDock Helpers/XDockRecovery; do
    cmp "build/XDock.app/Contents/$binary" "$app/Contents/$binary"
  done
done
echo "Verified XDock $version package, archive and signed Sparkle feed"
