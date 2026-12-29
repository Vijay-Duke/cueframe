#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/build/ios"
mkdir -p "$out"/{device,sim,include}
cd ios
export BLOOD_IOS_SDK=$(xcrun --sdk iphoneos --show-sdk-path)
export BLOOD_IOS_SIMULATOR_SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
../scripts/blood build --target ios-arm64 --emit staticlib --emit-header "$out/include/CueframeKit.h" -o "$out/device/libCueframeKit.a"
../scripts/blood build --target ios-sim-arm64 --emit staticlib --emit-header "$out/sim/CueframeKit.h" -o "$out/sim/libCueframeKit.a"
cmp "$out/include/CueframeKit.h" "$out/sim/CueframeKit.h"
echo 'module CueframeKit { header "CueframeKit.h" export * }' > "$out/include/module.modulemap"
tmp=$(mktemp -d)
xcodebuild -create-xcframework -library "$out/device/libCueframeKit.a" -headers "$out/include" \
    -library "$out/sim/libCueframeKit.a" -headers "$out/include" -output "$tmp/CueframeKit.xcframework"
ditto "$tmp/CueframeKit.xcframework" "$out/CueframeKit.xcframework"
