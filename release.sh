#!/bin/bash
# Build a signed, stapled archive only when both the identity and notary profile work.
set -euo pipefail
cd "$(dirname "$0")"
identity=${DEVELOPER_ID:-}
profile=${NOTARY_PROFILE:-XDock-notary}
if [[ "$identity" != "Developer ID Application: "* ]] ||
   ! security find-identity -v -p codesigning | grep -F "\"$identity\"" >/dev/null; then
  echo 'Missing Developer ID Application identity. See Release.md.' >&2
  exit 2
fi
xcrun notarytool history --keychain-profile "$profile" >/dev/null
mkdir -p build
out=$(mktemp -d "$PWD/build/release.XXXXXX")
./build.sh "$out"
app="$out/XDock.app"
fw="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
for nested in "$app/Contents/Helpers/XDockRecovery" "$fw"/XPCServices/*.xpc "$fw/Autoupdate" "$fw/Updater.app" "$app/Contents/Frameworks/Sparkle.framework" "$app"; do
  codesign --force --options runtime --timestamp --sign "$identity" "$nested"
done
codesign --verify --deep --strict --verbose=2 "$app"
ditto -c -k --keepParent "$app" "$out/submission.zip"
xcrun notarytool submit "$out/submission.zip" --keychain-profile "$profile" --wait --output-format json > "$out/status.json"
if [[ $(plutil -extract status raw "$out/status.json") != Accepted ]]; then
  echo "Notarization not accepted. See $out/status.json" >&2
  exit 3
fi
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=4 "$app"
if [[ -n ${INSTALLER_ID:-} ]]; then
  ./package.sh "$app"
  ./update-feed.sh "$app"
fi
cd "$out"
ditto -c -k --keepParent XDock.app XDock.zip
shasum -a 256 XDock.zip > XDock.zip.sha256
echo "Verified archive: $out/XDock.zip"
