# Verification for Cueframe 0.4.1

The [83-row inventory](inventory.md) compares the product to Scrawl at [706ea6e](https://github.com/kitlangton/scrawl/tree/706ea6e45ac4486781f566e0473e04d8da30101a). The app has no Scrawl dependency. The integration suite can optionally invoke an installed reference executable for a compatibility test.

## Release checks

| Check | Result |
|---|---|
| Blood on the main package | Type check, zero lint findings, 35 tests passed |
| Desktop studio | 24 tests passed, including shared core tests, selection and mask export. Mac headless snapshots rendered the main screen, quick tour, brief editor and settings |
| Apple helper | Entry-point check, 11 unit tests, recording and direct phone delegate callbacks, and permission panel construction passed |
| Win32 helper | Two unit tests passed. A disposable GitHub Windows desktop exercised tray command dispatch, the native overlay, read a button name from another process with UI Automation, captured a screenshot, recorded a desktop movie, and verified both bundles |
| Integration suite | 35 passed locally, including two-way Scrawl compatibility |
| Mac lifecycle | Launched the packaged app with an isolated library, recovered an interrupted movie, exercised Library, the first and fifth recent entries, stack recipient review, all six settings panes, latest, export and quit through the menu channel. The test observed progress and FFprobe verified a nine-second MP4 |
| Live capture | Repeated local recordings of a dedicated test window for about three seconds without microphone input. Verified the resulting frames, duration and separate window-only screenshot |
| iOS | Device and simulator static libraries packaged as an XCFramework. The arm64 simulator linked a C consumer, attached and removed a long-press recognizer and passive observer on a UIKit view, emitted a timeline, packaged a pending upload, and round-tripped it through the desktop CLI |
| Offline speech | Installed the two digest-pinned assets in a temporary folder. On Apple silicon and Ubuntu ARM64, Parakeet returned 23 and 3 timed words for its two included fixtures. The short transcript matched the expected phrase. Both fixtures also passed on Windows using the new absolute-path regression test |
| Distribution | Verified Mac ad-hoc signing, DMG checksum, extracted ZIP, sample opening, report generation and file integrity. Homebrew resolved the cask using a temporary local tap. An isolated home verified skill output, command installation and preservation of an existing file and link |
| Linux and Windows | [Portable checks](https://github.com/Vijay-Duke/cueframe/actions/runs/52669496826) and [desktop builds](https://github.com/Vijay-Duke/cueframe/actions/runs/52669496884) used the shipped Linux and Windows application sources. Both Linux builds checked the AppImage, isolated X11 recording, both clipboard formats, shortcuts, marker, click, ink, region, window, finish, cancel, PipeWire stream and synchronized PulseAudio input. The Linux portal test substitutes D-Bus consent responses. It uses real libportal, GStreamer and PipeWire |

The desktop sources in 0.4.1 are the same as 0.4.0 aside from version strings. The unlocked Mac window test ran during the 0.4.0 cycle. The session was locked during the post-download replay. The live test exits without recording when locked.

One ARM64 Docker run under heavy load (multiple simulator boots and local encoders) produced 4.292 seconds of video and 3.177 seconds of audio on a three-second fixture. The X11 input script also failed under load. Three consecutive isolated runs each measured 3.042 seconds of H.264 and 3.019 seconds of AAC. Saturated-host timing remains a risk. The desktop workflow checks duration and synchronization on both Linux architectures.

Two test programs build isolated copies of the native Blood helper. [Gesture replay](../tests/gestures.py) replaces the input and clock sources, disables posted events and verifies both formats on a private pasteboard. It exercises the AppKit overlay, all four target switches, pins, drawing, lines, clicks, drags, scroll counts, marks, undo, cancellation, finish and clipboard conflict handling. [Mac policy tests](../tests/mac_policies.py) simulate the system services for display geometry, exclusions, login, microphone selection, permission responses and volume ramps. They leave actual system settings untouched.

The 11-second demo ran to completion. Tray tests constructed both recording bar styles. The [upgrade test](../tests/upgrade.py) rejected tampered metadata and a corrupted ZIP, installed a signed update into a disposable home and repeated the version check. The Linux fixtures denied shortcut binding, verified the session was closed, retried successfully and stopped a pending picker before consent.

The 0.4.0 simulator test exposed an iOS foreground upload crash when processing a successful retry. CueframeKit 0.4.1 holds the destination and pending file until the network completion callback. The [HTTPS fixture](../tests/ios_delivery.py) uses a one-day certificate trusted only by a disposable simulator. It checks authentication, compares both requests to the original bytes, responds with 503 and then 201, and checks pending file removal. The active timer can take two ticks to pass its retry deadline.

The [shortcut fixture](../tests/studio_keys.py) runs the Blood studio with a simulated occupied key in a temporary home. It tests all letters, custom modifier preferences, collision rollback, disabled paste and invalid inputs. The private pasteboard tests also simulate chip drops on text fields, buttons and a target that loses focus.

The [0.3.0 download test](https://github.com/Vijay-Duke/cueframe/actions/runs/52663598330) exposed a Windows bug when creating audio.wav at an absolute path. The 0.3.1 fix keeps the drive letter or share when resolving a new output. Windows CI now runs this scenario with the real offline model before uploading any candidate. The iOS SDK was unchanged. A second simulator run linked against the actual distributed SDK and produced four keyframes and two marks after an initial wait for UIKit on a fresh device.

The catalog check verifies all 83 names, statuses and behavior descriptions, numbered source links and evidence entries. The [inventory](inventory.md) includes 65 stable features, six experiments, six branches and six proposals. This is a scope check. A test for one part of a row cannot demonstrate the entire interaction across every platform.

A real loopback socket supplied the project directory for a Mac routing test. It produced a suggestion, rejected a misleading URL and kept the query string and directory out of the ranking. Browser and terminal support for the focused document attribute varies and still needs live checks.

The expanded delivery test submitted two identical authenticated uploads to a local receiver and verified a single prompt. It also exercised manual page registration, then two live recordings of isolated test windows with a mock session. Cancellation left the bundle local. The second capture reached the mock exactly once.

The integration suite uses loopback servers for OpenCode, dev-site registration, Hex, and authenticated ingest. SSH and SCP commands are intercepted by local test programs. Tests also cover malformed paths, symlinks, invalid selections, audio alignment, HEVC, zoom, covers, compression, recovery, downloads, retention, retries, one-shot hooks and duplicate imports.

The Mac live check requires an unlocked graphical session and recording permission. It creates its own test window, passes its numeric identifier to the recorder, and never selects the full display. Exit 77 means the session is locked. CI runs the live check only when its runner is unlocked and already has recording permission.

Physical iPhone mirroring, cable transfer, ReplayKit permission and microphone flows, end-to-end HTTPS delivery to a real service, Apple Speech recognition, physical audio hardware, login registration, interactive accessibility paste, Homebrew upgrade execution, background network transfers, interactive Windows target selection and physical Windows hardware were not certified. No signing identity was available for Apple notarization. The app is a preview. Physical multiple-display transitions and GNOME/KDE portal dialogs remain unverified. The Linux smoke test does not require access to the user's desktop.

## Reproduce

Use an Apple silicon Mac with Xcode, Python 3 and FFmpeg including FFprobe, libx264 and libx265. Install qrencode for the QR fixture. Ubuntu installations need curl, tar and bzip2 to download and unpack the offline speech model. The wrappers use a checksum-pinned compiler. Set `SCRAWL_BIN` only if the optional reference is outside Applications.

```sh
scripts/blood check
scripts/blood lint
scripts/blood test
(cd native && ../scripts/blood check apple.main && ../scripts/blood test)
(cd win && ../scripts/blood check && ../scripts/blood test)
scripts/build.sh
python3 tests/catalog.py
python3 tests/integration.py
python3 tests/installed.py
python3 tests/gestures.py
python3 tests/studio_keys.py
python3 tests/mac_policies.py
python3 tests/studio.py
tests/live.sh
python3 tests/delivery.py
export CUEFRAME_MODEL_DIR=$(mktemp -d)
build/cueframe speech-model --parakeet --install
tests/offline.sh
scripts/ios.sh
SIMULATOR_UDID=YOUR_BOOTED_TEST_DEVICE tests/ios.sh
python3 tests/ios_delivery.py build/ios/CueframeKit.xcframework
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

## Linux test environments

Use the Ubuntu build and dependency steps in [the viewer workflow](../.github/workflows/viewer.yml). Run tests/linux.sh only inside a private Xvfb display. It drives synthetic clicks, hotkeys and a clipboard selection. Run tests/portal.sh inside a new D-Bus session in a disposable environment. It starts temporary PipeWire and WirePlumber processes and supplies synthetic video. The audio regression test uses a new null sink on a disposable PulseAudio server, then checks the H.264 and AAC durations and signal level. The actual operating system permission dialog requires a separate desktop check.

~~~sh
xvfb-run -a dbus-run-session tests/linux.sh
xvfb-run -a dbus-run-session tests/portal.sh
xvfb-run -a dbus-run-session tests/shortcuts.sh
export XDG_RUNTIME_DIR=$(mktemp -d)
pulseaudio --start --exit-idle-time=-1
xvfb-run -a tests/pulse.sh
pulseaudio --kill
~~~

## Release downloads

Run the following from a checkout of the release tag. The archive check covers nine files, including CPU types, the two iOS headers, package digests and archive paths. The [download workflow](../.github/workflows/download.yml) also tests a clean model install and the packaged CLI on Windows and both Linux architectures.

~~~sh
mkdir -p build/download
gh release download v0.4.1 --dir build/download
python3 tests/release.py build/download
python3 tests/upgrade.py build/download
~~~
