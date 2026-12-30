#!/bin/bash
# Invoked by ios_delivery.py on its disposable simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${CUEFRAME_DISPOSABLE_SIMULATOR:?Use tests/ios_delivery.py to create a fresh simulator}"

kit="$(cd "$1" && pwd)/ios-arm64-simulator"
udid="$CUEFRAME_DISPOSABLE_SIMULATOR"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/Fixture.app"
mkdir "$app"
cat >"$tmp/fixture.m" <<'EOF'
#import <UIKit/UIKit.h>
#define main runFixture
#include "kit.c"
#undef main
@interface Harness:NSObject<UIApplicationDelegate>
@end
@implementation Harness
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts {
    NSString *base = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/take"];
    NSString *movie = [[NSBundle mainBundle] pathForResource:@"invite" ofType:@"mp4"];
    [[NSFileManager defaultManager] copyItemAtPath:movie toPath:[base stringByAppendingPathExtension:@"mp4"] error:nil];
    char *args[]={"Fixture",(char *)[base UTF8String]};
    int result = runFixture(2,args);
    if (!result) [@"OK" writeToFile:[base stringByAppendingPathExtension:@"result"] atomically:YES encoding:4 error:nil];
    return YES;
}
@end
int main(int argc,char**argv) {
  @autoreleasepool {return UIApplicationMain(argc,argv,nil,NSStringFromClass(Harness.class));}
}
EOF
cat >"$app/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Fixture</string>
<key>CFBundleIdentifier</key><string>io.github.cueframe.SimulatorFixture</string>
<key>CFBundleName</key><string>Fixture</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>18.0</string>
<key>UILaunchScreen</key><dict/>
</dict></plist>
EOF
xcrun -sdk iphonesimulator clang -target arm64-apple-ios26.0-simulator -I"$kit/Headers" -Itests "$tmp/fixture.m" "$kit/libCueframeKit.a" -framework Foundation -framework ReplayKit -framework UIKit -lobjc -o "$app/Fixture"
cp assets/invite.mp4 "$app/"
codesign -s - "$app"
xcrun simctl install "$udid" "$app"
id=io.github.cueframe.SimulatorFixture
xcrun simctl launch --terminate-running-process "$udid" "$id"
files="$(xcrun simctl get_app_container "$udid" "$id" data)/Documents"
for i in {1..75}; do [ -e "$files/take.result" ] && break; sleep 1; done
test -s "$files/take.result"
cp "$files"/take.* "$tmp/"
python3 tests/kit.py "$tmp"
"${CUEFRAME_BIN:-build/cueframe}" import "$tmp/take.json" --out "$tmp/result.scrawl"
"${CUEFRAME_BIN:-build/cueframe}" verify "$tmp/result.scrawl"
echo "UIKit app, SDK and Mac roundtrip passed"
