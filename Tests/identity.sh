#!/bin/bash
# Keep the release identity stable even if a different key is selected locally.
set -euo pipefail
app=${1:?Pass the path to XDock.app}
expected=$(cat "$(dirname "$0")/signing.requirement")
[[ -n "$expected" ]] || exit 1
codesign --verify --deep --strict -R="$expected" "$app"
actual=$(codesign -d -r- "$app" 2>&1 | sed -n 's/^designated => //p')
if [[ "$actual" != "$expected" ]]; then
  echo "XDock designated requirement changed. Review the migration before publishing." >&2
  exit 1
fi
