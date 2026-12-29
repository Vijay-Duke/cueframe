#!/bin/bash
set -e
dir=$(mktemp -d)
cp assets/invite.mp4 "$dir/take.mp4"
xcrun -sdk iphonesimulator clang -target arm64-apple-ios26.0-simulator -Ibuild/ios/include tests/kit.c build/ios/sim/libCueframeKit.a -framework Foundation -framework ReplayKit -framework UIKit -lobjc -o "$dir/smoke"
xcrun simctl spawn "${SIMULATOR_UDID:?Choose a test simulator}" "$dir/smoke" "$dir/take"
python3 tests/kit.py "$dir"
build/cueframe import "$dir/take.json" --out "$dir/result.scrawl"
build/cueframe verify "$dir/result.scrawl"
