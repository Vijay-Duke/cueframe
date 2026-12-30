# Cueframe

Record a screen interaction, mark the problem as it happens, and share only the moments someone needs to reproduce it.

[Download 0.4.1](https://github.com/Vijay-Duke/cueframe/releases/tag/v0.4.1) · [Command guide](docs/integrations.md) · [iOS SDK](ios/README.md) · [Feature inventory](docs/inventory.md) · [Test coverage](docs/testing.md)

![Cueframe reviewing an annotated invite dialog with searchable keyframes, evidence selection and sharing controls](docs/viewer.png)

## Try it in a minute

Open the studio with an empty library. The example shows a successful invitation with a button that can still be pressed twice.

1. Search for **twice**. Select the result and choose **Only this**.
2. Press **B** to compare the previous moment. Press **B** again and drag over the email address to hide it in shared images.
3. Choose **Edit brief**, adjust the title, and cycle through Brief, Bug, Review or Timeline. Switch narration off to leave spoken captions out.
4. Choose **Report HTML**. The file opens offline and includes only selected images. The original recording stays on your computer.

On the supplied example, a single-frame HTML handoff is about **7.2× smaller** than the full capture directory. This measures bytes transferred. There has been no usability study establishing a fivefold improvement in overall UX.

## Install

| Platform | Download | Contents |
|---|---|---|
| Apple silicon, macOS 15+ | [DMG](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/Cueframe-0.4.1-macos-arm64.dmg) · [ZIP](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/Cueframe-0.4.1-macos-arm64.zip) | Menu bar, studio, recorder and CLI |
| Windows x64 | [ZIP](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/Cueframe-0.4.1-windows-x64.zip) | Studio, Win32 recording helper and CLI |
| Linux x64 | [AppImage](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/Cueframe-0.4.1-linux-x64.AppImage) · [tarball](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/Cueframe-0.4.1-linux-x64.tar.gz) | Studio, indicator, X11 recorder and Wayland portal support |
| Linux ARM64 | [AppImage](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/Cueframe-0.4.1-linux-arm64.AppImage) · [tarball](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/Cueframe-0.4.1-linux-arm64.tar.gz) | Same Linux preview on ARM64 |
| iOS arm64 | [XCFramework](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/CueframeKit-0.4.1.xcframework.zip) | Blood library for devices and Apple silicon simulators |

Verify the downloaded file against [SHA256SUMS.txt](https://github.com/Vijay-Duke/cueframe/releases/download/v0.4.1/SHA256SUMS.txt). The Mac app is ad-hoc signed. It has no Apple notarization and Gatekeeper can block launch. The Windows archive is unsigned. Build from source if you prefer.

**Media requirements.** Install FFmpeg with FFprobe and libx264 for movie recording and processing. HEVC needs libx265. Reviewing existing frames, making reports and opening the included example work without a codec installation. On Mac run `brew install ffmpeg`. QR generation and OCR optionally use `qrencode` and `tesseract`. The [cask](Casks/cueframe.rb) contains the pinned DMG digest. You can tap the project with `brew tap vijay-duke/cueframe https://github.com/Vijay-Duke/cueframe.git` and install with `brew install --cask vijay-duke/cueframe/cueframe`. Review the cask before granting any trust requested by Homebrew. There is also an [Arch build recipe](packaging/arch/PKGBUILD).

On Mac, drag Cueframe into Applications and launch it. Settings can link the CLI to `~/.local/bin`. On Windows, unpack the entire folder and open `cueframe-viewer.exe`. On Linux, make the AppImage executable or unpack the archive and start `./cueframe-viewer`. Keep the shipped executables and assets together.

**Linux preview.** Ubuntu 24.04 users can install the runtime dependencies with the following command. The AppImage includes the four Blood executables. Media libraries, desktop integration and codecs come from the operating system.

~~~sh
sudo apt install ffmpeg curl bzip2 libportal1 libayatana-appindicator3-1 libgtk-3-0t64 libxi6 libxext6 xdotool \
  gstreamer1.0-x gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-plugins-ugly \
  gstreamer1.0-plugins-bad gstreamer1.0-pipewire gstreamer1.0-pulseaudio xdg-desktop-portal
~~~

On X11 use **Alt–Shift–S**, **Alt–Shift–4** and **Alt–Shift–V**. Click a window or drag an area. Press **F8** to finish or **Esc** to cancel. The timer and ink can appear in the movie. Wayland displays the system sharing chooser and requires a desktop portal backend and PipeWire. Choose **Enable desktop shortcuts** in the indicator and approve the portal request. Use **Alt–Shift–I** to toggle drawing and **Alt–Shift–M** to flag a moment. Drawing and pins require XWayland on a display or area stream. Window streams support flags. Paste can ask for keyboard access for one Ctrl+V. If the desktop declines, paste manually. A region requires XWayland coordinates aligned with the selected display. Prefer window capture on scaled desktops.

The four-step quick tour saves its place. Choose **Restart quick tour** in Settings to repeat it. On macOS 26 choose **Glass recording bar** in the menu for the translucent style. On Windows enable **UI Automation labels** in Recording to identify controls at marks. Automatic copying of the brief and sheet is optional on all three desktops.

**Check for Updates…** on Mac checks a signed feed. Users who opt in can upgrade on quit once a day. Standard Homebrew installations use the cask. Direct installs in Applications or ~/Applications verify the signed version, archive digest and app identity before replacing the app. This signature authenticates the update to Cueframe. Apple notarization is separate.

## Capture and review

The Mac studio starts with its microphone off. Choose the target beside Record. Grant Screen Recording when macOS prompts. If a grant has not reached the running process, choose Reopen Cueframe from the access check. Enable Accessibility only for features that need it, such as pasting into a different application.

| Mac control | Action |
|---|---|
| Option–Shift–S | Start or finish recording |
| Option–Shift–4 | Screenshot an area |
| Shift while moving the pointer | Draw ink |
| Option–Shift while moving | Draw a straight line |
| Shift-click | Place a numbered pin |
| Option–Shift–M | Mark the current time |
| Command–Z or Escape during capture | Undo the last stroke or cancel |
| Arrow keys and Space in review | Move between frames and toggle inclusion |
| Command–Shift–C | Copy the selected sheet and brief |
| Command–Option–Shift–C | Copy one moment without its local path and keep the selection intact |
| Option–Shift–V | Paste the latest **full capture** into the front app |

On Mac, click a highlighted window to select it, or press **L** for the list. On Windows, left-click the notification icon to record or finish. Right-click for the capture menu. Use **Alt–Shift–S** to start or finish and **Alt–Shift–4** to capture a region. Hover over a window and press Enter to capture its client area with a recent FFmpeg build that supports gdigrab window handles. Screen capture uses the monitor under the pointer. **F8** also finishes and **Esc** cancels. **Alt–Shift–V** offers the original contact sheet and brief on the clipboard. Receiving apps pick the supported format.

On Mac, enabling both **Suggest sessions** and **Accessibility labels** lets Cueframe use the focused window title, document path and local development server directory and focused Ghostty pane for session suggestions. See [local publishing and page context](docs/integrations.md#optional-page-and-publishing-context) for additional opt-in sources. A suggestion by itself cannot send a recording.

**Review before sharing.** Covers change image pixels in the selected sheet and HTML report. They are temporary. Check the title, captions and every selected frame separately. The source movie, frames, original sheet, session sends and paste-latest command still contain original material. Never send the original folder when a recipient should see only the reviewed evidence.

![Previewing a template, editable title and selected frame notes](docs/brief.png)

## Command line

```sh
cueframe demo --out invite.scrawl
cueframe verify invite.scrawl
cueframe search invite.scrawl twice
cueframe inspect invite.scrawl --brief Bug --select 4 --no-path
cueframe report invite.scrawl --select 4 --out highlight.html
cueframe zoom invite.scrawl --mark 2
cueframe export invite.scrawl --zoom --out walkthrough.mp4
```

`cueframe --help` lists the commands. The [integration guide](docs/integrations.md) covers microphone devices, offline speech, imports, cleanup, pairing, SSH, agent delivery, local web registration and retry behavior.

## Build and test

The application code is written in [Blood](https://blood-lang.org/). The build uses Blood 0.0.26 and locked Blood packages. There are no Swift sources, Swift packages, Scrawl libraries or Scrawl executables in the application. The desktop uses Blood UI. The Mac helper calls Apple frameworks directly. The iOS SDK exports a C ABI. Windows uses Win32 and FFmpeg. Shell and Python scripts orchestrate builds and tests.

```sh
scripts/blood check
scripts/blood lint
scripts/blood test
scripts/build.sh
python3 tests/integration.py
scripts/ios.sh
```

The Mac app and iOS SDK builds require macOS and Xcode. On Linux, use `scripts/blood build -o build/cueframe` after creating `build/`, then `python3 scripts/viewer.py`. Build the recorder from the linux directory and the tray from panel using the [desktop workflow](.github/workflows/viewer.yml). For Windows, use the pinned compiler and steps in the [CI workflow](.github/workflows/test.yml). See [verification](docs/testing.md) for the separate live-window and iOS simulator checks.

## Scope

Cueframe is an independent implementation of the [Scrawl](https://github.com/kitlangton/scrawl) workflow. It reads and writes compatible bundles. The [83-row comparison](docs/inventory.md) distinguishes stable features, experiments, proposed features and remaining gaps. Desktop behavior varies by platform. Phone hardware, drag-and-drop permissions and interactive shortcuts still need hands-on testing. Scrawl itself is used only in an optional interoperability test.

[MIT license](LICENSE) · [Scrawl attribution](docs/Scrawl-LICENSE) · [Blood notices](docs/blood)
