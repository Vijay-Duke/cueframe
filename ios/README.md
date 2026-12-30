# CueframeKit

CueframeKit is a Blood library with a generated C ABI. The XCFramework includes arm64 slices for iOS and iOS Simulator. It has no Swift, SwiftPM or ScrawlKit dependency.

## Integration

1. Add `CueframeKit.xcframework` to the host target as a static library. Link Foundation, UIKit, ReplayKit and libobjc. Keep the framework linked even when your host only looks up its Objective-C classes dynamically.
2. Set a meaningful `NSMicrophoneUsageDescription` when enabling microphone capture. Only enable the recorder in consenting builds or sessions.
3. Create an app-private directory such as `Documents/Cueframe`. Use its absolute path, dimensions in points, and a unique base name without an extension. Call the exported functions on the main thread.

```c
#include <CueframeKit.h>

bool install_capture(uint64_t view, const char *directory) {
    return cue_install(view, directory, "Checkout", 390, 844, true);
}

void record_context(void) {
    cue_note(0, "cart", "two items");
    cue_note(2, "", "Payment");
    cue_note(3, "", "Submit pressed");
    cue_note(1, "", "");
}
```

Pass the address of a live UIKit view as `view`. The installed recognizer toggles capture on a three-finger long press. Remove it with `cue_uninstall(view)`. Call `cue_observe(view, true)` on an approved view to passively log touch coordinates during recording, then `cue_observe(view, false)` to remove it. Keep sensitive controls outside the observed hierarchy. To supply labels or filter individual touches, leave the observer off and forward relevant touches through `cue_touch(id, phase, x, y, label)`. Phase numbers 0 through 3 mean down, move, up and cancel. Use a stable numeric ID for each contact. Send normalized labels free of sensitive information. Use `cue_stroke(true, x, y)` at stroke start and `false` for each following point.

## Explicit recording

Call `cue_start(base, app, width, height, mic)` and `cue_stop()` for your own controls. A zero return means the request was accepted. ReplayKit completes asynchronously. Inspect `cue_status()` before adding events or moving the output.

| Status | Meaning |
|---|---|
| 0 | Idle |
| 1 | Starting |
| 2 | Recording or collecting a host timeline |
| 3 | Finishing |
| 4 | Saved |
| 9 | Failed |

Use `cue_timeline(base, app, width, height)` and `cue_commit()` for a host-owned movie. The host can add supplemental metadata to the JSON before calling `cue_pack(base)`. The matching MP4 and JSON must exist first. A host can also consume the files directly for its own submission workflow.

## Delivery

The host decides whether to accept a pairing link. Display the destination, ask the user before changing it, and keep the token in the host’s secure credential storage. Pass the **full HTTPS ingest URL**, including `/ingest`, and the bearer secret to `cue_submit(base, endpoint, token)` for a single asynchronous attempt. Returning true means the task started. On matching 2xx responses, the library removes the pending file and leaves the source JSON and MP4 intact.

Call `cue_delivery(directory, endpoint, token)` on app activation to start retrying that directory’s pending files. Retry intervals increase from 15 seconds to 30 minutes. `cue_delivery_off()` stops future polls. Allow in-flight requests to finish. Timers can pause during suspension. Pending files persist across app restarts. Use a separate directory per destination. The development-device CLI can also import those files over USB.

### Background uploads

Call `cue_background("org.example.myapp.cueframe")` once on the main thread before `cue_delivery` or `cue_submit` to opt into a system background URL session. Use an identifier unique to your app and keep it stable between launches. Already scheduled file transfers can continue during suspension. The configuration disables background launch events. Reattach on launch to process outstanding completions and retry remaining files. The active app still schedules retries. The receiver deduplicates repeated payloads. A force quit, network policy or a moved sandbox directory can delay delivery. The host must use an HTTPS endpoint it trusts and avoid redirects.

## Verification

Build using `scripts/ios.sh` from the project root. Test the latest product with `SIMULATOR_UDID=<booted-simulator> tests/ios.sh`. The test links a C consumer to the real library, creates a host timeline, verifies packet contents, and imports a synthetic movie. This test does not authorize ReplayKit, capture a physical screen, or make a public network request.
