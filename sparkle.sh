#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dir=build/sparkle
mkdir -p "$dir"
cd "$dir"
sha=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
verify(){ echo "$sha  Sparkle.tar.xz" | shasum -a 256 -c -; }
if [[ ! -f Sparkle.tar.xz ]] || ! verify; then
  curl --proto '=https' -fLsS --retry 3 https://github.com/sparkle-project/Sparkle/releases/download/2.11.1/Sparkle-2.11.1.tar.xz -o Sparkle.tar.xz
  verify
fi
tar xf Sparkle.tar.xz Sparkle.framework bin LICENSE
