# Scrawl inventory

Baseline [706ea6e](https://github.com/kitlangton/scrawl/tree/706ea6e45ac4486781f566e0473e04d8da30101a). The 83 entries below describe the reference, including proposed changes. See [implementation status](../README.md) for what ships in Cueframe. Adapted from the upstream feature map under the [MIT license](Scrawl-LICENSE).

The first three columns describe Scrawl. The fourth column describes Cueframe on macOS unless a platform is named. The fifth links to source and lists verification evidence or a check to perform. Experiments, proposals and unmerged branches are included separately from released behavior. See [test coverage](testing.md) for what was exercised on real hardware, in simulators or with fixtures.

## Start a capture

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Record the screen | stable@0.3.4 | Press the shortcut and Scrawl records the display under the pointer once the keys come up, with a red edge glow as the cue. | Global shortcut and red outline on the display under the pointer | [01](../native/capture.blood) · Live window test. Check pointer display and shortcut release on two monitors
scrawl:// links | stable@0.3.15 | Other apps start captures and open Scrawl's windows with scrawl:// links, so a launcher can give each its own hotkey. | Both URL schemes, all seven launcher actions, case folding, trailing slash and six settings panes. Confirmation required. Extra parameters rejected for capture actions | [02](../native/tray.blood) · Allowlist tests. Confirm scheme ownership in Launch Services
Switch target as it starts | stable@0.3.4 | The capsule opens onto Area · Window · Screen · iPhone for 3.5 s; a chip restarts the capture on that target. | 3.5-second switcher on each studio take. Previous attempts move to local .Trash | [03](../native/overlay.blood) · Mac monitor replay covered all four choices. Check consecutive switches during capture
Choose What to Record… | stable@0.3.4 | The menu's picker opens on the pointer's display: drag an area, click a window, or pick Screen or iPhone. | Area drag, click a highlighted window, screen or iPhone. L opens the window list | [04](../native/picker.blood) · Overlapping-window geometry test. Check all four picker paths
Auto-crop | stable@0.3.4 | Screen captures crop each keyframe to the window or region you worked in; uncropped frames stay in frames-full/. | Activity and window crops. Full display frames stay in frames-full | [05](../core/windows.blood) · Crop and dwell tests plus test_autocrop
More than one display | stable@0.3.4 | The picker, overlay and capsule follow the pointer between displays; each capture belongs to one display. | The window picker spans displays. Screen uses the pointer at start. Area starts on the chosen display and clips at its edge | [06](../native/picker.blood) · Cross-origin geometry test. Physical monitor transitions pending
What to record and Recent Area | review:#69 | A Recording setting picks what the shortcut records, including the last area drawn, reused without another drag. | Per-display recent area stored beside captures. Studio remembers the target | [07](../native/capture.blood) · mac_policies.py saves, restores and rejects a stale rectangle on a simulated display
Screenshots | branch:proto/screenshots | ⌥⇧4 takes a still of an area, window or screen into a one-frame bundle. | Shortcut for area and separate screen, window and area choices | [08](../engine/native.blood) · Live window still and verified X11 and Windows screenshots

## While recording

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Draw with ⇧ | stable@0.3.4 | Hold ⇧ and move to draw red ink over any app; it fades after release and is redrawn on the keyframes. | Shift draws with a live overlay, a release fade and permanent frame marks | [09](../native/monitor.blood) · Mac replay, X11 input and image overlay tests. Physical Mac gestures pending
Pins | stable@0.3.4 | ⇧-click drops a numbered pin: a brief pulse on screen, a mark on the keyframe. | Shift-click pulses a numbered badge and saves the pin | [10](../native/overlay.blood) · Mac replay and X11 pin event. Verify pulse visually
Undo and cancel | stable@0.3.4 | Undo removes the last stroke; Esc cancels the selection or the capture. | Command-Z and Escape | [11](../native/monitor.blood) · Mac replay removed the last pin and exercised Escape and Cancel. X11 Escape passed
Clicks pass through | stable@0.3.4 | Clicks, drags and scrolls reach the app underneath and are recorded; keyframes show a ripple. | Pass-through, positions, cursor trail, wheel deltas when available and scroll counter fallback | [12](../native/monitor.blood) · Mac replay and X11 quick-click test. Test wheel distance on a physical trackpad
Capsule | stable@0.3.4 | The capsule shows the time with Finish and Cancel on the display in use; on a Mac it's a native Metal panel, black or glass. | Black AppKit panel or optional native glass on macOS 26. Reduce Transparency keeps the opaque style | [13](../native/overlay.blood) · tray-check builds both styles. Gesture replay verifies hit regions. Scaled screens pending
Own windows left out | stable@0.3.6 | Scrawl's capsule, picker and overlay, and macOS prompts over a Screen or Area capture, stay out of the recording. | Excludes Cueframe, the studio and several macOS prompt processes. Other system windows may still appear | [14](../native/capture.blood) · mac_policies.py verifies exclusion list membership. Full-display visual check pending
Lower other audio | stable@0.3.13 | Ramps the output volume down to a set level while recording and back when it ends. | Adjustable output level on supported devices with restoration and a manual-change check | [15](../native/environment.blood) · Test doubles verified both ramps and manual override protection. Hardware output pending
Transcribe while recording | experiment:liveTranscribe | Streams the microphone to Apple Speech during the capture, so finishing waits only for the last words. | Optional live Apple Speech on the Mac ScreenCaptureKit microphone stream with post-capture fallback | [16](../native/live.blood) · Callback wiring and disabled path tested. Spoken live timing pending
Straight lines | review:#5 | Hold ⌥⇧ while drawing for a straight line from where the stroke began. | Option-Shift draws a straight line | [17](../native/monitor.blood) · Mac replay verifies exactly two endpoints and retains a multi-point freehand stroke
SwiftUI capsule | branch:feat/swiftui-pill | A SwiftUI capsule drawn by the helper in place of the Metal one, kept out of captures. | Blood AppKit implementation with equivalent timer, finish and cancel controls | [18](../native/overlay.blood) · Mac replay verifies finish and cancel with real AppKit panels and simulated inputs

## Finishing

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Finish | stable@0.3.4 | Press the shortcut again or Finish; a press within 0.4 s of the start is ignored. | Shortcut, Finish and duration limit. 400 ms shortcut guard | [19](../native/monitor.blood) · Duration, replayed shortcut, Finish button and X11 F8. Check physical shortcut timing
Copied, with a Paste chip | stable@0.3.4 | The summary text goes to the clipboard and the capsule shows Copied with a Paste chip; drag the chip onto a window to paste there. | Opt-in automatic copy on all three desktops. Mac Paste chip can target an accessible text field | [20](../native/services.blood) · Private pasteboard readback and simulated editable, button and mismatched focus targets passed. Real app drop pending
Paste the latest capture | stable@0.3.4 | ⌥⇧V pastes the contact sheet and then the summary into the app in front. | Option-Shift-V sends PNG then text. Stops if another app takes focus or the clipboard changes | [21](../native/services.blood) · Private pasteboard verified image then text and interrupted on a clipboard conflict. Real app focus and paste pending
Image and text on one clipboard | experiment:clipboardImage | Copies the contact sheet with the text, so one Ctrl+V attaches the image in a browser or Electron composer. | PNG plus text in one clipboard operation. The receiving app selects the format | [22](../win/desktop.blood) · Private Mac pasteboard, Windows clipboard CI and X11 image and text readback
Review window | stable@0.3.4 | Open Latest Capture shows the bundle's keyframes and timeline in a window. | Moments, search, frame selection, comparison, editable brief title, export | [23](../viewer/main.blood) · test_studio and review navigation tests
Recent captures in the menu | experiment:recentCaptures | The menu bar lists the five newest captures with thumbnails; clicking one opens it in the review window, and its clipboard button copies its summary for an agent. | Five thumbnails with Open and Copy actions and a separate Paste latest command | [24](../native/tray.blood) · tests/studio.py exercises the first and fifth entry. Verify visible order and clipboard content
Recover unbuilt captures | stable@0.3.12 | A capture whose bundle never got built (the app died first) is built at the next launch. | Launch checks unfinished recordings after 30 seconds. CLI recovery is also available | [25](../viewer/run.blood) · test_recovery and studio.py verify rebuilding an interrupted capture on launch
Capture stack | branch:proto/capture-stack | The finished frame flies into a card under the capsule or at the screen edge, to drag, open or send. | Animated, optional 12-second stack with three recent sheets, draggable paths, Open, Copy, Send for review and Hide | [26](../native/tray.blood) · tray-check builds the stack and studio.py exercises recipient review. Drag and visual placement pending
Run a command per capture | review:#43 | Runs your own command once each bundle is written, so any agent or script can receive captures. | Absolute executable path via --after or CUEFRAME_AFTER_CAPTURE | [27](../engine/native.blood) · test_hook verifies exact bundle path and single invocation

## What the agent gets

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
The bundle | stable@0.3.4 | A .scrawl folder with contact-sheet.png, frames/, summary.md, scrawl.json, the recording and audio.wav. | Compatible folder format. Silent recordings have no WAV and screenshots have no movie | [28](../engine/media.blood) · test_demo and test_interoperability
Contact sheet and frames | stable@0.3.4 | Keyframes in time order, each with a number chip, the ink and click ripples drawn on, and no captions. | Ordered, numbered images with marks and click rings | [29](../engine/paint.blood) · Crop coordinates, test_covers and test_interoperability
Keyframe selection | stable@0.3.4 | Keyframes are cut on marks, clicks, flags and settled screen changes, never on speech pauses: 6 up to 40 s, at most 12. | Independent scoring of interactions, cues and visual changes. Timing differs | [30](../core/selection.blood) · Frame budget, mark priority and visual-change tests
summary.md | stable@0.3.4 | Each keyframe line gives what was done and the words said while it was on screen, split at clause boundaries. | Time-aligned phrases grouped by punctuation, duration and pauses. Exact boundaries can differ | [31](../core/brief.blood) · Clause, filtered handoff and test_portable_cli
Spoken cues | stable@0.3.4 | Saying “now”, “here”, “look” or “watch” cuts a keyframe when that screen differs from the ones already chosen. | Compares small RGB samples from candidate frames and suppresses visually repeated spoken cues | [32](../core/selection.blood) · Repeated-cue suppression and scene-change tests
Numbered marks | stable@0.3.7 | Several marks on one keyframe are numbered ①② in the text, never on the image; scrawl zoom --mark finds one. | Mark IDs in text and numbered pins in images | [33](../core/brief.blood) · test_zoom and test_interoperability
Agent context | experiment:agentContext | The summary names what clicks and marks land on, from Accessibility (UI Automation on Windows) and dev-page events. | Opt-in Mac Accessibility names, Windows UI Automation names, development page controls, imported labels and app context | [34](../native/environment.blood) · test_dev_pages verifies tab, origin and label timing. Windows CI read a real control. Check live Mac Accessibility
Text under marks | review:#56 | Reads the text under a mark or drag with Vision when Accessibility can't name it (with agentContext). | Vision recognition on Mac with local Tesseract fallback for unlabeled marks | [35](../engine/media.blood) · test_vision reads the sample dialog. Check small mark crops in other locales
Apple Speech | stable@0.3.4 | On-device transcription with word times: SpeechAnalyzer on macOS 26, SFSpeechRecognizer on macOS 15. | SFSpeechRecognizer on-device with word timing. No SpeechAnalyzer | [36](../native/services.blood) · Audio fixtures and word timing tests. On-device Apple recognition pending
Parakeet on device | stable@0.3.6 | Transcribes with Hex's Parakeet model, or downloads Scrawl's own copy (730 MB) at first launch. | Checksum-pinned optional English Parakeet 110M with sherpa-onnx, plus Hex | [37](../engine/speech.blood) · Two timed speech fixtures on Mac and ARM64 Linux. Windows model install and absolute-path narrated import verified
Hex | stable@0.3.4 | Transcribes with whichever model a running Hex has ready; falls back to Apple Speech if Hex fails. | Local v2 API, estimated times, Apple fallback on narrated Mac recordings | [38](../engine/connect.blood) · test_local_hex with local API fixture
Your own model | stable@0.3.13 | Runs your own program on the audio and reads a JSON transcript from it. | Absolute executable receives the WAV path and returns JSON | [39](../engine/speech.blood) · test_audio custom transcriber

## Delivery and routing

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Dev-site captures to their session | stable@0.3.4 | A capture that ends on a localhost dev site goes to that project's newest OpenCode session, and is still copied. | Exact local origin and newest active project root rechecked at completion. Automation requires opt-in on both sides. Opt-in Accessibility document detection and local server directory suggestions on Mac | [40](../engine/routing.blood) · test_loopback_hint uses a real local port. tests/delivery.py exercises approval, cancellation and sending to a mock session
/sdk.js page registration | stable@0.3.4 | A dev page that loads Scrawl's /sdk.js names its session or project folder. | SDK data-session and data-directory, focus heartbeat, per-tab blur protection and expiry. Page-supplied recipients require manual review | [41](../engine/receiver.blood) · test_dev_pages covers stale tabs, origin and session mismatch
Smart routing | experiment:smartRouting | Weighs more clues (tab, Ghostty pane, window title, transcript) and sends with a 3 s undo, or offers a choice. | Evidence ranking, saved decisions, alternate sessions and cancel countdown. Optional Ghostty pane, front window, local browser, app checkout, page owner and publishing history evidence | [42](../engine/smart.blood) · test_publisher covers nested mappings, symlinks, child sessions, conflicts and SQLite history. Live Ghostty pending
Retries | stable@0.3.4 | A send OpenCode didn't take is retried every 15 s, backing off to 30 min, for a day. | Retry receipts bind message, contact sheet, endpoint and recipient. Studio polls every 15 seconds | [43](../engine/connect.blood) · test_delivery checks 503 recovery and altered image rejection
Agent on another Mac | stable@0.3.4 | Sends captures to the OpenCode server on another Mac over SSH, copying the bundle there first. | SSH copy and submission via Cueframe on a configured host | [44](../engine/routing.blood) · test_ssh_delivery with intercepted SSH and SCP
Agents on other machines | branch:feat/remote-agents | Syncs captures to remote agent hosts and pastes the remote paths. | SSH copy-only mode prints remote bundle paths. Optional text paste on Mac | [45](../engine/routing.blood) · test_ssh_delivery checks remote-only paths. Real remote paste pending
Safer delivery defaults | review:#27 | Ingest listens on loopback only, automatic delivery becomes opt-in, and pairing changes ask first. | Loopback listener, bearer token and explicit routing | [46](../engine/receiver.blood) · test_ingest, test_unsafe and test_dev_pages

## iPhone

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Cabled iPhone | stable@0.3.4 | Pick iPhone with a phone plugged in: a mirror opens, the phone's own video records with your narration, and ink works over the mirror. | Direct AVFoundation movie output with a separate mirror, Mac microphone and ink. Preview fallback via --mirror-preview. Physical device unverified | [47](../native/phone.blood) · Mock delegate completion. Physical cable and narration pending
ScrawlKit | stable@0.3.4 | A Swift package for your iOS app: a three-finger long press records the app with narration, touches, strokes and events. | CueframeKit Blood XCFramework, ReplayKit long press, narration, optional passive UIKit touch observer, strokes and host events | [48](../ios/touches.blood) · Simulator UIView, observer, gesture and timeline. Physical ReplayKit pending
HTTPS endpoint and outbox | stable@0.3.4 | A setup link can point at an HTTPS endpoint; recordings queue on the phone and upload in the background with retries. | HTTPS submission and persistent pending files. Optional iOS background sessions continue scheduled uploads. Retry timers need an active app | [49](../ios/outbox.blood) · Simulator outbox preserved exact bytes across HTTPS 503 and 201 responses. Background execution pending
App context | stable@0.3.4 | The app names its screen and adds key/values, which the summary shows beside each keyframe. | Screen and context hooks in the iOS library | [50](../ios/kit.blood) · Simulator context assertions and test_phone
Host app hooks | stable@0.3.14 | A team endpoint, a timeline supplement and a submit hook let a host app handle recordings itself. | Host can supply the movie, add events and consume pending files | [51](../ios/outbox.blood) · Simulator host movie and timeline commit
Pairing link | stable@0.3.4 | scrawl link prints a setup link and QR code with this Mac's Tailscale and LAN addresses; usbApps adds a cabled fallback. | Setup link and QR with opt-in Tailscale and LAN address discovery. The user supplies trusted HTTPS service and certificate | [52](../engine/receiver.blood) · test_discovery with stub address and test_ingest with QR generation
Import a recording | stable@0.3.4 | scrawl import builds a bundle from an AirDropped .mp4 and its timeline. | Movie or JSON and latest Downloads pair | [53](../engine/media.blood) · test_phone and test_downloads
Headless ingest | stable@0.3.4 | scrawl serve takes ScrawlKit uploads on an always-on Mac without the app running. | Loopback upload receiver with token checks, deduplication, optional session submission and USB import | [54](../engine/receiver.blood) · test_ingest and test_usb. Real USB trust flow pending

## Settings

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Settings window | stable@0.3.4 | General, Recording, Storage, Permissions, Agents & API (Agents on Windows) and About, from the menu's Settings…. | General, Record, Storage, Access, Agents and About in the studio | [55](../viewer/main.blood) · Headless snapshot and all six menu commands. Check focus order and scrolling
Custom shortcuts | stable@0.3.4 | Record new keys for Record and Paste; Scrawl turns down combinations the system or another app uses, and Paste can be turned off. | Custom letter keys, optional Control, paste toggle and rollback of failed shortcut changes on Mac and Windows | [56](../viewer/session.blood) · All letters, collision rollback, invalid inputs and disabled paste with simulated key registration. Real OS conflicts pending
Launch at login | stable@0.3.4 | A switch in General. | Mac ServiceManagement toggle, subject to OS approval | [57](../native/settings.blood) · mac_policies.py checked both selector choices and failure. Actual Login Items registration pending
Microphone | stable@0.3.4 | Pick an input with a live level meter; a missing device falls back to the default and says so. | Selected input test with a live six-second AVFoundation meter and missing-input fallback | [58](../native/settings.blood) · Selected, missing and denied input tested with doubles. Physical input level pending

## Storage and retention

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Keep recordings | stable@0.3.4 | Video and audio go to the Trash after 7 days and whole bundles after 30; Settings › Storage picks 7, 30 days or Forever. | Keep forever by default, or media and bundle schedules of 7/30 and 30/90 days | [59](../engine/storage.blood) · Retention policy tests and test_pin
Hourly cleanup | stable@0.3.14 | Cleanup passes run hourly instead of daily and take zoom/ sheets with the media. | Hourly media cleanup including zoom sheets. Skips already cleared captures | [60](../engine/storage.blood) · test_retention_cycles exercises dry-run, pin, repeat, zoom and whole-bundle removal
Pin a capture | stable@0.3.4 | scrawl pin keeps a capture out of cleanup; scrawl clean --dry-run shows what a pass would do. | Pin and dry-run support | [61](../engine/storage.blood) · test_pin and retention policy unit test
Shrink iPhone video | stable@0.3.4 | A minute after a cabled capture, its video is re-encoded to HEVC at 1600 px (750 MB to 72 MB in one test). | Opt-in one-minute checks for smaller HEVC conversions with original preservation | [62](../engine/export.blood) · test_phone_compression with synthetic phone movie
Choose the captures folder | stable@0.3.14 | Settings › Storage picks where new captures go instead of Application Support; an unusable folder falls back to the built-in one. | Custom location shared by CLI and studio. Missing folder falls back to default | [63](../engine/storage.blood) · test_library_setting

## CLI and agent skill

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Command-line tool | stable@0.3.4 | Settings › Agents & API (Agents on Windows) links scrawl onto PATH and it always runs the app's current copy; Homebrew links it too. | Settings can install a command link to ~/.local/bin on Mac | [64](../native/settings.blood) · tests/installed.py verifies a temporary home, repeat install and existing commands
Agent skill | stable@0.3.4 | bunx skills add kitlangton/scrawl teaches an agent to read a paste and use the CLI; scrawl skill prints it. | Bundled SKILL.md and cueframe skill | [65](../assets/SKILL.md) · tests/installed.py compares CLI skill output with packaged and source copies
scrawl zoom | stable@0.3.4 | A dense sheet of frames around a time, a phrase that was said, or a numbered mark. | Time, phrase or mark | [66](../core/brief.blood) · test_zoom with time, phrase and mark
inspect and frames | stable@0.3.4 | Print summary.md, scrawl.json or the marks; pull plain PNGs of a time range. | Summary, manifest, marks and PNG extraction | [67](../core/cli.blood) · test_frames and test_portable_cli
send and route | stable@0.3.4 | Queue a capture into a session (refusing a different one than recorded without --reroute); see where a URL would route. | Explicit session, project lookup, SSH and focus registration | [68](../engine/dispatch.blood) · test_project, test_delivery and test_ssh_delivery
reprocess | stable@0.3.4 | Rebuild a bundle with the current rules, another transcriber, or an experiment turned on. | Creates a new bundle. Retranscription is an explicit in-place operation | [69](../engine/media.blood) · test_rebuild and test_audio
Auto-crop playground | stable@0.3.4 | scrawl autocrop --serve opens sliders that run the real crop on a capture and copy the settings as JSON. | --serve opens a local interactive page with 51 margin positions per frame, computed in Blood. JSON settings can be copied | [70](../engine/playground.blood) · test_autocrop validates generated interactive preview

## Export

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
scrawl export | stable@0.3.4 | One .mp4 with ink, pins and clicks burned in, cropped to the activity, audio in sync; --zoom eases toward clicks and marks. | MP4 with optional ink, clicks, fixed crop, eased activity zoom and HEVC | [71](../engine/export.blood) · test_export and camera bounds
Export from the menu | experiment:videoExport | Export Last Capture as Video… saves to ~/Movies/Scrawl with progress beside the menu bar icon. | Export latest to Movies/Cueframe with encoder percentage and elapsed time in the menu bar | [72](../viewer/session.blood) · test_export checks FFmpeg progress and final frame counts. studio.py observed percentage and a nine-second MP4

## Install and updates

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
Mac download and Homebrew | stable@0.3.4 | A notarized DMG for Apple silicon, or brew install --cask kitlangton/tap/scrawl. | Ad-hoc signed ZIP and DMG with a local Homebrew cask. No notarization | [73](../Casks/cueframe.rb) · DMG verification and ad-hoc signature. Developer ID required for notarization
Automatic updates | stable@0.3.4 | The Mac app updates itself with Sparkle; Check for Updates… is in the menu and Settings › About. | Opt-in daily upgrades on quit for Homebrew and direct Mac installs. Direct updates verify a signed manifest and swap the app atomically | [74](../native/updates.blood) · tests/upgrade.py covers unchanged, altered, corrupted and valid direct updates. Live cask upgrade pending
Windows zip | stable@0.3.6 | scrawl.exe for Windows 10 (2004) and later on x64, unsigned, without automatic updates. | Unsigned x64 portable archive | [75](../.github/workflows/test.yml) · Windows CI movie, screenshot and PNG clipboard
Linux AppImage | branch:feat/linux | AppImages for x86_64 and aarch64 (Ubuntu 24.04+), published by hand as linux-preview-N. | x64 and ARM64 AppImages and tarballs for Ubuntu 24.04 with external runtime dependencies | [76](../scripts/appimage.sh) · Both architectures run AppImage sample verification in CI
AUR package | review:#81 | yay -S scrawl-linux-bin installs the AppImage with a scrawl command. | Local PKGBUILD supplied. No AUR publication | [77](../packaging/arch/PKGBUILD) · Check source checksums. AUR publication pending
Welcome tour | stable@0.3.4 | A welcome, an 11 s demo of ⌥⇧S, one permissions checklist and a first capture; it resumes where any quit left it. | Four resumable steps, example movie, 11-second shortcut demo, interactive sample, permissions and recording controls | [78](../viewer/main.blood) · Tour state test, headless guide render, guide-check and full demo playback
Drag-in permission card | stable@0.3.4 | For Screen Recording and Accessibility, a card flies to System Settings so you drag Scrawl into the list. | Animated draggable application path and direct settings links. Respects Reduce Motion | [79](../native/settings.blood) · Packaged card-check and simulated permission states. System Settings drop pending
Reopens after a grant | stable@0.3.4 | If a Screen Recording grant doesn't reach the running app, Scrawl reopens itself on the same screen. | Rechecks access on request and at capture time. Reopens the app on the same access screen if the helper sees a grant the tray cannot see. Manual relaunch remains available | [80](../native/tray.blood) · Simulated grant and relaunch responses. Test system restart on a fresh grant

## Platforms

Function | Upstream state | Behavior | Cueframe 0.4.1 | Evidence and checks still needed
---|---|---|---|---
macOS | stable@0.3.4 | Apple silicon, macOS 15 or later; live transcription and Liquid Glass need macOS 26. | Apple silicon macOS 15+ using AppKit and ScreenCaptureKit | [81](../native/main.blood) · Native compilation, isolated recording and still verification
Windows | stable@0.3.6 | Windows 10 (2004) and later on x64: the same app, without the iPhone, export, Sparkle or the tab URL. | Win32 overlay, pointer monitor, area, isolated client capture, shortcuts, gesture logs, opt-in UI Automation names, text and PNG clipboard, notification area menu | [82](../win/main.blood) · Windows runner captures, clipboard and UI Automation button. Physical multi-monitor and microphone pending
Linux preview | branch:feat/linux | X11, and GNOME and KDE on Wayland through XWayland; without the iPhone, export, agent context, Sparkle or the tab URL. | X11 recording, selections, ink, pins, hotkeys, indicator and two-format clipboard. Wayland portal capture, shortcuts, marks and one-shot authorized paste. Drawing needs a display or area stream with aligned XWayland coordinates | [83](../linux/main.blood) · Xvfb and PipeWire with simulated portal consent, shortcut rejection and retry, paste, drawings and cancellation. GNOME and KDE dialogs pending

## Developer tools

The reference source also has internal commands for permission probing, motion scenes, spring tuning, synthetic crop fixtures, timed capture simulation, crop evaluation and window diagnostics. Its public CLI includes app, demo, record, import, devices, retranscribe, reprocess, recover, mic, hex, inspect, frames, zoom, export, clean, pin, autocrop, send, route, preview, link, serve and skill.
