#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
scripts/blood build -o build/cueframe
(cd native && ../scripts/blood check apple.main && ../scripts/blood build -o ../build/cueframe-apple)
python3 scripts/viewer.py
app=build/Cueframe.app/Contents
mkdir -p "$app"/{MacOS,Resources}
cp build/{cueframe,cueframe-viewer,cueframe-apple} "$app/MacOS/"
cp mac/Info.plist "$app/"
cp -R assets/. "$app/Resources/"
cp -R docs/blood "$app/Resources/"
cp LICENSE docs/Scrawl-LICENSE "$app/Resources/"
codesign --force --deep -s - build/Cueframe.app
codesign --verify --deep --strict build/Cueframe.app
