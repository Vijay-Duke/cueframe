# Verification for Cueframe 0.1

The comparison baseline is [Scrawl 0.3.15](https://github.com/kitlangton/scrawl/tree/706ea6e45ac4486781f566e0473e04d8da30101a). The [inventory](inventory.md) includes proposed and experimental features as well as stable behavior.

## Reproduce locally

Run from the root on Apple silicon with Xcode 26, Python 3 and FFmpeg including ffprobe. Scrawl is optional for the two-way compatibility test. Set `SCRAWL_BIN` for installations outside Applications.

```sh
scripts/blood check
scripts/blood lint
scripts/blood test
scripts/build.sh -O
codesign --verify --deep --strict build/Cueframe.app
python3 tests/integration.py
python3 scripts/viewer.py
tests/live.sh
swift build --triple arm64-apple-ios18.0 --sdk "$(xcrun --sdk iphoneos --show-sdk-path)"
```

The live test requires Screen Recording access. It creates a synthetic animated window and selects only that window by ID for three seconds with the microphone disabled. It also takes a screenshot of that test window. Tests use temporary directories and local HTTP fixtures. They never send prompts to an actual agent. Tests that require external programs skip when those programs are unavailable.

## Results

| Check | Result on development hardware |
| --- | --- |
| Clean clone, Blood 0.0.26 | Type checks passed, zero lint findings, 19 core tests passed |
| Standalone viewer | 15 passed, including 14 shared engine tests and one navigation and selection test |
| Optimized Mac build | 22 integration tests passed with no skips, ad-hoc signature verified |
| ScreenCaptureKit | 3,222 ms recording, six frames, no microphone track. Single-frame screenshot passed |
| iOS | CueframeKit compiled for arm64 iOS 18, simulated phone timeline and authenticated upload exercised |
| Windows x64 | Hosted CLI and viewer builds, unit tests and generated FFmpeg recording passed |
| Linux x86-64 | Hosted CLI build, tests, Xvfb display recording, verification and HTML generation passed |

See [GitHub Actions](https://github.com/Vijay-Duke/cueframe/actions) for run-specific logs. The Mac build emits Swift concurrency warnings in pinned media helpers and a deprecation warning for synchronous frame extraction.

The integration suite covers bidirectional bundle inspection, damaged paths and selection errors, zoom sheets, cropping, pinning, rebuilding interrupted recordings, H.264 and HEVC exports, audio/video timestamps, offline report escaping, pixel covers, custom speech output, simulated Hex and OpenCode responses, phone upload authorization, HEVC compression of a synthetic cabled capture, and dev-page origin and focus checks. A selected PNG sheet test checks the covered image after scaling.

## UX checks

Using the bundled nine-second example, verify that the review opens at frame four, **B** allows comparison, and **Copy this moment only** includes the circled button and omits the local folder path. Check that the original selection stays intact. Open **Edit brief**, disable narration, select a different format and inspect the resulting text. Cover an address on one frame, export only that frame to HTML and reopen it offline.

On the packaged six-frame example, a one-frame HTML file measured 285,528 bytes against 1,831,710 bytes of original bundle files. The example illustrates the size savings from choosing evidence. The report omits the movie and other frames. This measurement says nothing about how quickly a person can use either application.

A fivefold UX improvement remains an unverified design goal. A comparative study should use the same reproduction tasks in both apps, rotate their order between participants and measure time to a correct handoff, unwanted disclosures, missing evidence and first-attempt success. No participant study has been run.

## Remaining manual checks

- Physical iPhone pairing, USB recording and interruptions during a real transfer.
- Real microphone and speech model accuracy across locales, live Hex and OpenCode sessions and browser-triggered automatic sends.
- Windows desktop capture with a real display and interactive Windows viewer rendering.
- Actual keyboard conflicts, Accessibility grants, assistive technology, multiple monitors and hardware disconnects.
- Distribution on clean machines with different signing and device policies.
