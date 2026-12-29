# Verification for Cueframe 0.2.1

The [83-row inventory](inventory.md) compares the product to Scrawl at [706ea6e](https://github.com/kitlangton/scrawl/tree/706ea6e45ac4486781f566e0473e04d8da30101a). The app has no Scrawl dependency. The integration suite can optionally invoke an installed reference executable for a compatibility test.

## Release checks

| Check | Result |
|---|---|
| Blood on the main package | Type check, zero lint findings, 30 tests passed |
| Desktop studio | 22 tests passed, including shared core tests, selection and mask export. Mac headless snapshots rendered the main screen, quick tour, brief editor and settings |
| Apple helper | Entry-point check, six unit tests, recording and direct phone delegate callbacks, and permission panel construction passed |
| Win32 helper | Two unit tests passed. A disposable GitHub Windows desktop exercised the native overlay, captured a screenshot, recorded a desktop movie, and verified both bundles |
| Integration suite | 30 passed locally, including two-way Scrawl compatibility |
| Mac lifecycle | Launched the packaged app with an isolated library, opened Library through the menu channel, then quit |
| Live capture | [macOS 15 on the release commit](https://github.com/Vijay-Duke/cueframe/actions/runs/52630958935/job/162868935529) recorded an isolated window without microphone input for 3,110 ms, extracted four frames, and verified a separate single-window screenshot. Earlier live tests passed locally. The local session was locked during the last rerun |
| iOS | Device and simulator static libraries packaged as an XCFramework. The arm64 simulator linked a C consumer, emitted a timeline, packaged a pending upload, and round-tripped it through the desktop CLI |
| Offline speech | Installed the two digest-pinned assets in a temporary folder. Parakeet recognized 23 timed words in its first bundled English test clip |
| Distribution | Verified Mac ad-hoc signing, DMG checksum, extracted ZIP, sample opening, report generation and file integrity. Homebrew resolved the cask using a temporary local tap |
| Linux and Windows | [Portable checks](https://github.com/Vijay-Duke/cueframe/actions/runs/52630958935) and [desktop builds](https://github.com/Vijay-Duke/cueframe/actions/runs/52631081142) used the release application sources. Linux captured a virtual X11 screen and exercised the AppImage CLI |

The integration suite uses loopback servers for OpenCode, dev-site registration, Hex, and authenticated ingest. SSH and SCP commands are intercepted by local test programs. Tests also cover malformed paths, symlinks, invalid selections, audio alignment, HEVC, zoom, covers, compression, recovery, downloads, retention, retries, one-shot hooks and duplicate imports.

The Mac live check requires an unlocked graphical session and recording permission. It creates its own test window, passes its numeric identifier to the recorder, and never selects the full display. Exit 77 means the session is locked. CI runs the live check only when its runner is unlocked and already has recording permission.

Physical iPhone mirroring, cable transfer, ReplayKit permission and microphone flows, end-to-end HTTPS delivery to a real service, Apple Speech recognition, physical audio hardware, login registration, interactive accessibility paste, Homebrew upgrade execution, background network transfers, interactive Windows target selection and physical Windows hardware were not certified. No signing identity was available for Apple notarization. The app is a preview.

## Reproduce

Use an Apple silicon Mac with Xcode, Python 3 and FFmpeg including FFprobe, libx264 and libx265. Install qrencode for the QR fixture. The wrappers use a checksum-pinned compiler. Set `SCRAWL_BIN` only if the optional reference is outside Applications.

```sh
scripts/blood check
scripts/blood lint
scripts/blood test
(cd native && ../scripts/blood check apple.main && ../scripts/blood test)
(cd win && ../scripts/blood check && ../scripts/blood test)
scripts/build.sh
python3 tests/integration.py
tests/live.sh
scripts/ios.sh
SIMULATOR_UDID=YOUR_BOOTED_TEST_DEVICE tests/ios.sh
codesign --verify --deep --strict build/Cueframe.app
```

The native entry check covers reachable Apple code. A package-wide check in that subdirectory also visits unused Objective-C class-builder functions in Blood 0.0.26’s external `objc` package and rejects their unsafe capabilities. The helper uses direct Objective-C messaging and compiles without those functions.

## Size measurement

```sh
build/cueframe demo --out example.scrawl
build/cueframe report example.scrawl --select 4 --title "Invite button stays active after sending" --out Invite.html
python3 - <<'PY'
from pathlib import Path
full = sum(p.stat().st_size for p in Path("example.scrawl").rglob("*") if p.is_file())
report = Path("Invite.html").stat().st_size
print(full, report, full / report)
PY
```

One release run produced 1,330,401 bytes across the full directory and 185,460 bytes for the HTML report. The result varies with the path length, image encoding and recording. This comparison intentionally excludes the video and unrelated moments from the report. It measures transfer size only.
