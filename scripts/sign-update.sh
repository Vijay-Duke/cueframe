#!/bin/bash
# Run on the release Mac after building the distribution ZIP.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(awk -F'"' '/version:/{print $2; exit}' package.blood)
zip="${1:?Supply the release directory}/Cueframe-$version-macos-arm64.zip"
key="${CUEFRAME_SIGNING_KEY:-$HOME/.local/share/cueframe-release/mac.pem}"
test -r "$key" && test -r "$zip" || exit 1
mkdir -p updates
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
digest=$(shasum -a 256 "$zip" | awk '{print $1}')
printf '{"version":"%s","sha256":"%s"}\n' "$version" "$digest" >"$temp/mac.json"
/usr/bin/openssl dgst -sha256 -sign "$key" -out "$temp/mac.sig" "$temp/mac.json"
/usr/bin/openssl dgst -sha256 -verify updates/mac.pem -signature "$temp/mac.sig" "$temp/mac.json"
cp "$temp/mac.json" "$temp/mac.sig" updates/
