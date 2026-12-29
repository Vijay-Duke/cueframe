#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
revision=706ea6e45ac4486781f566e0473e04d8da30101a
mkdir -p build/apple
while read -r digest filename; do
  dest="build/apple/$filename"
  if [ ! -f "$dest" ] || ! echo "$digest  $dest" | shasum -a 256 -c --status; then
    curl --fail --location --retry 3 -sS "https://raw.githubusercontent.com/kitlangton/scrawl/$revision/helper/$filename" -o "$dest"
    echo "$digest  $dest" | shasum -a 256 -c
  fi
done < scripts/apple.sha256
