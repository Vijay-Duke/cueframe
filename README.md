# Cueframe

Record a bug, circle the control that failed, and give a coding agent the few frames it needs to reproduce it.

[Download the preview](https://github.com/Vijay-Duke/cueframe/releases/tag/v0.1.0) · [Feature inventory](docs/inventory.md) · [Integration guide](docs/integrations.md) · [Test coverage](docs/testing.md)

![Cueframe reviewing a duplicate invite issue with the fourth frame selected](docs/review.png)

**Try it without recording.** Open Cueframe on a Mac with an empty library. The included example shows a button that stays enabled after an invitation is sent. Select the fourth moment, press **B** to compare it with an earlier frame, then choose **Export → Copy this moment only**. Paste the annotated image and short brief into a composer that accepts both formats.

## Downloads

| Platform | Package | What runs |
| --- | --- | --- |
| Apple silicon, macOS 15+ | [Mac ZIP](https://github.com/Vijay-Duke/cueframe/releases/download/v0.1.0/Cueframe-0.1.0-macos-arm64.zip) | Native recorder and library, Blood viewer, both command-line tools |
| Windows x64 | [Windows ZIP](https://github.com/Vijay-Duke/cueframe/releases/download/v0.1.0/Cueframe-0.1.0-windows-x64.zip) | Blood viewer, CLI and timed desktop capture via FFmpeg |
| Linux x86-64 | [Linux archive](https://github.com/Vijay-Duke/cueframe/releases/download/v0.1.0/Cueframe-0.1.0-linux-x64.tar.gz) | Blood CLI, timed X11 capture via FFmpeg and HTML review |

This is a developer preview. The Mac app has an ad-hoc signature and no Apple notarization. Windows binaries are unsigned. An operating system may block downloaded binaries. You can build locally using the instructions below. Check downloaded archives against [SHA256SUMS.txt](https://github.com/Vijay-Duke/cueframe/releases/download/v0.1.0/SHA256SUMS.txt).

## Record on Mac

1. Open **Cueframe.app**. Open the menu beside **Record** for full screen, a window, a region, your recent region or a connected iPhone. The Mac app starts with the microphone off. Turn on narration to include speech.
2. Press **⌥⇧S** to start. Grant Screen Recording when prompted. The capsule offers other recording targets for the first 3.5 seconds. Switching discards the initial take to Trash.
3. Move the pointer with **Shift** held to draw. **Option-Shift** draws a line. **Shift-click** places a pin. Use **⌘Z** to undo a stroke, the flag to bookmark a moment, or **Esc** to cancel.
4. Press **⌥⇧S** again to finish. Review opens on the last marked moment when one exists. You can change the shortcuts and default recording target in Settings.

For a still image, press **⌥⇧4** and select an area. The Record menu also offers window and full-screen screenshots. Each creates a one-frame bundle without audio or movie. In Settings → Privacy & Security you can drag the app into a permission list and reopen it after granting access.

### From a recording to a report

- **Find the moment.** Search captures by title, app or narration. Search inside the recording for a phrase or action, filter by marks, then choose **Use matches** to include just those frames.
- **Compare states.** Use the arrow keys to move between frames. Press **B** and drag the divider to inspect what changed. Space toggles movie playback.
- **Choose the evidence.** Check individual moments or use **⌘⌥⇧C** to copy just the current frame and its brief without a local folder path. This leaves the previous selection intact.
- **Shape the request.** Open **Edit brief**, choose Brief, Bug, Review or Timeline, edit the title and preview what will be copied. **⌘⇧C** copies the brief.
- **Share locally.** Export selected moments as a single HTML file anyone can open offline. For motion, export a fixed-view or automatically zoomed MP4.

**Privacy matters.** Covers applied in **Export → Cover details in this frame** obscure pixels in the selected HTML report and selected contact sheet. Check captions, labels, the title and every other frame separately. Covers and frame choices are temporary. They leave the source files, original contact sheet, MP4 and full-bundle sends unchanged. The paste-latest shortcut **⌥⇧V** uses the full capture. A recipient with the folder path may be able to read everything. Share only the reviewed HTML file when the originals must stay private.

## Portable Blood tools

The viewer and CLI operate on a local `.scrawl` folder. Windows users can drag the folder onto `cueframe-viewer.exe` or pass the folder path in a terminal.

![The standalone Blood viewer displaying the selected moment and brief controls](docs/viewer.png)

Each archive includes a synthetic `invite.scrawl` and an offline `Invite.html` report. Run these commands in the unpacked directory. The first command generates synthetic footage without accessing a display. Recording requires FFmpeg with libx264 on PATH. Viewing, inspecting and making HTML from existing frames work without FFmpeg.

```sh
./cueframe-core record example.scrawl --source test --duration 5
./cueframe-core verify example.scrawl
./cueframe-core inspect example.scrawl --brief Bug
./cueframe-core report example.scrawl --select 2,3 --no-narration > highlights.html
./cueframe-viewer example.scrawl
```

For a real recording use `--source desktop` on Windows or `--source x11` on a local Linux X11 display. Recording starts immediately, covers the desktop and stops after 2–600 seconds. These portable modes sample the movie at timed intervals and omit audio, overlays and input tracking. Linux users can open the exported HTML in a browser. On Windows use PowerShell 7.4+ or cmd for binary-safe UTF-8 redirection.

## Build from source

Use Git, Python 3 and an Apple silicon Mac with Xcode 26 for the native app. The compiler wrapper fetches a checksum-verified [Blood](https://blood-lang.org/) 0.0.26 toolchain when needed. The first build needs internet access.

```sh
git clone https://github.com/Vijay-Duke/cueframe.git
cd cueframe
scripts/build.sh -O
open build/Cueframe.app
build/cueframe --help
```

To build only the CLI on macOS or Linux, run `mkdir -p build && scripts/blood build -o build/cueframe-core`. On Windows install Blood 0.0.26, then run `blood build -o cueframe-core.exe`. Build the optional Mac or Windows viewer with `python3 scripts/viewer.py` or `python scripts/viewer.py`. The viewer build stages the shared Blood modules together with its pinned UI dependencies.

## Implementation status

Cueframe is an independent project inspired by [Scrawl](https://github.com/kitlangton/scrawl). It reads and writes Scrawl-style bundles. The [83-entry comparison](docs/inventory.md) distinguishes shipped features from experiments and tracks differences.

- [Blood engine](core) implements frame selection, annotation descriptions, transcript alignment, crop and camera planning, brief generation, report rendering, delivery decisions, ingest parsing and retention rules. It builds as a native CLI and a static library with a C interface.
- [Blood viewer](viewer) implements graphical review, frame selection, navigation and clipboard actions using Blood UI.
- [Mac host](mac) uses SwiftUI, AppKit, ScreenCaptureKit and AVFoundation for system access, recording, playback and native review. The build downloads four checksum-pinned Scrawl helpers for speech and media, export, iPhone mirroring and playback volume. [CueframeKit](Sources/CueframeKit) wraps a pinned ScrawlKit dependency for iOS.
- The primary Mac workflow runs independently of a Scrawl installation. Some advanced commands still use its executable. Automatic project discovery, live speech preview, a bundled Parakeet model, automatic updates and full Windows recording parity remain open.

## License

[MIT](LICENSE). Scrawl contributions are covered by the [upstream MIT license](docs/Scrawl-LICENSE). See [Blood notices](docs/blood/THIRD-PARTY-NOTICES.md) for additional attributions. FFmpeg is an optional external executable.
