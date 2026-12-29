#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/deps.sh
app=build/Cueframe.app/Contents
mkdir -p "$app"/{MacOS,Resources}
if [ "${SKIP_BLOOD:-}" != 1 ]; then
  scripts/blood build --emit staticlib --emit-header build/cue.h -o build/libcue.a
  scripts/blood build -o build/cueframe-core
fi
swiftc -j 8 -swift-version 5 -target arm64-apple-macos15 -import-objc-header build/cue.h mac/*.swift build/apple/*.swift build/libcue.a -o "$app/MacOS/cueframe" "$@"
cp mac/Info.plist "$app/"
mkdir -p build/Cueframe.iconset
swift scripts/Icon.swift
iconutil -c icns build/Cueframe.iconset -o "$app/Resources/Cueframe.icns"
cp -R docs/blood "$app/Resources/"
cp LICENSE "$app/Resources/"
cp docs/Scrawl-LICENSE "$app/Resources/"
cp skills/cueframe/SKILL.md "$app/Resources/"
codesign --force -s - build/Cueframe.app
printf '#!/bin/bash\nexec "$(dirname "$0")/Cueframe.app/Contents/MacOS/cueframe" "$@"\n' > build/cueframe
chmod +x build/cueframe
