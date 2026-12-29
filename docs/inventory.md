# Scrawl inventory

Baseline [706ea6e](https://github.com/kitlangton/scrawl/tree/706ea6e45ac4486781f566e0473e04d8da30101a). The 83 entries below describe the reference, including proposed changes. See [implementation status](../README.md) for what ships in Cueframe. Adapted from the upstream feature map under the [MIT license](Scrawl-LICENSE).

The first three columns describe Scrawl. The last column describes the macOS implementation unless a platform is named. Experiments, proposals and unmerged branches are included separately from released behavior. See [test coverage](testing.md) for what was exercised on real hardware, in simulators or with fixtures.

## Start a capture

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Record the screen | stable@0.3.4 | Press the shortcut and Scrawl records the display under the pointer once the keys come up, with a red edge glow as the cue. | Global shortcut and red outline on the display under the pointer
scrawl:// links | stable@0.3.15 | Other apps start captures and open Scrawl's windows with scrawl:// links, so a launcher can give each its own hotkey. | cueframe:// links go through a confirmation dialog
Switch target as it starts | stable@0.3.4 | The capsule opens onto Area · Window · Screen · iPhone for 3.5 s; a chip restarts the capture on that target. | First 3.5 seconds in the Mac studio. One restart, initial take moved into local .Trash
Choose What to Record… | stable@0.3.4 | The menu's picker opens on the pointer's display: drag an area, click a window, or pick Screen or iPhone. | Area drag, click a highlighted window, screen or iPhone. L opens the window list
Auto-crop | stable@0.3.4 | Screen captures crop each keyframe to the window or region you worked in; uncropped frames stay in frames-full/. | Activity and window crops. Full display frames stay in frames-full
More than one display | stable@0.3.4 | The picker, overlay and capsule follow the pointer between displays; each capture belongs to one display. | The window picker follows the pointer across displays. Screen and area use the pointer’s display at start or an explicit index
What to record and Recent Area | review:#69 | A Recording setting picks what the shortcut records, including the last area drawn, reused without another drag. | Per-display recent area stored beside captures. Studio remembers the target
Screenshots | branch:proto/screenshots | ⌥⇧4 takes a still of an area, window or screen into a one-frame bundle. | Shortcut for area and separate screen, window and area choices

## While recording

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Draw with ⇧ | stable@0.3.4 | Hold ⇧ and move to draw red ink over any app; it fades after release and is redrawn on the keyframes. | Shift draws with a live overlay, a release fade and permanent frame marks
Pins | stable@0.3.4 | ⇧-click drops a numbered pin: a brief pulse on screen, a mark on the keyframe. | Shift-click pulses a numbered badge and saves the pin
Undo and cancel | stable@0.3.4 | Undo removes the last stroke; Esc cancels the selection or the capture. | Command-Z and Escape
Clicks pass through | stable@0.3.4 | Clicks, drags and scrolls reach the app underneath and are recorded; keyframes show a ripple. | Click and drag positions, scroll activity, cursor trail. No scroll distance
Capsule | stable@0.3.4 | The capsule shows the time with Finish and Cancel on the display in use; on a Mac it's a native Metal panel, black or glass. | AppKit panel with elapsed time and finish and cancel controls
Own windows left out | stable@0.3.6 | Scrawl's capsule, picker and overlay, and macOS prompts over a Screen or Area capture, stay out of the recording. | Excludes Cueframe, the studio and several macOS prompt processes. Other system windows may still appear
Lower other audio | stable@0.3.13 | Ramps the output volume down to a set level while recording and back when it ends. | Optional fade to 20% on supported outputs. Respects manual changes
Transcribe while recording | experiment:liveTranscribe | Streams the microphone to Apple Speech during the capture, so finishing waits only for the last words. | After recording only
Straight lines | review:#5 | Hold ⌥⇧ while drawing for a straight line from where the stroke began. | Option-Shift draws a straight line
SwiftUI capsule | branch:feat/swiftui-pill | A SwiftUI capsule drawn by the helper in place of the Metal one, kept out of captures. | AppKit panel built directly from Blood

## Finishing

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Finish | stable@0.3.4 | Press the shortcut again or Finish; a press within 0.4 s of the start is ignored. | Shortcut, Finish and duration limit. 400 ms shortcut guard
Copied, with a Paste chip | stable@0.3.4 | The summary text goes to the clipboard and the capsule shows Copied with a Paste chip; drag the chip onto a window to paste there. | Optional automatic copy with drag to an accessible text field
Paste the latest capture | stable@0.3.4 | ⌥⇧V pastes the contact sheet and then the summary into the app in front. | Option-Shift-V copies the sheet and text together and posts one paste
Image and text on one clipboard | experiment:clipboardImage | Copies the contact sheet with the text, so one Ctrl+V attaches the image in a browser or Electron composer. | One pasteboard with PNG and text. Receiving app decides what to accept
Review window | stable@0.3.4 | Open Latest Capture shows the bundle's keyframes and timeline in a window. | Moments, search, frame selection, comparison, editable brief title, export
Recent captures in the menu | experiment:recentCaptures | The menu bar lists the five newest captures with thumbnails; clicking one opens it in the review window, and its clipboard button copies its summary for an agent. | Five titles with contact-sheet thumbnails and a paste-latest action
Recover unbuilt captures | stable@0.3.12 | A capture whose bundle never got built (the app died first) is built at the next launch. | Launch checks unfinished recordings after 30 seconds. CLI recovery is also available
Capture stack | branch:proto/capture-stack | The finished frame flies into a card under the capsule or at the screen edge, to drag, open or send. | No floating stack. Recent captures stay available from the menu and library
Run a command per capture | review:#43 | Runs your own command once each bundle is written, so any agent or script can receive captures. | Absolute executable path via --after or CUEFRAME_AFTER_CAPTURE

## What the agent gets

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
The bundle | stable@0.3.4 | A .scrawl folder with contact-sheet.png, frames/, summary.md, scrawl.json, the recording and audio.wav. | Compatible folder format. Silent recordings have no WAV and screenshots have no movie
Contact sheet and frames | stable@0.3.4 | Keyframes in time order, each with a number chip, the ink and click ripples drawn on, and no captions. | Ordered, numbered images with marks and click rings
Keyframe selection | stable@0.3.4 | Keyframes are cut on marks, clicks, flags and settled screen changes, never on speech pauses: 6 up to 40 s, at most 12. | Independent scoring of interactions, cues and visual changes. Timing differs
summary.md | stable@0.3.4 | Each keyframe line gives what was done and the words said while it was on screen, split at clause boundaries. | Time-aligned phrases grouped by punctuation, duration and pauses. Exact boundaries can differ
Spoken cues | stable@0.3.4 | Saying “now”, “here”, “look” or “watch” cuts a keyframe when that screen differs from the ones already chosen. | Compares small RGB samples from candidate frames and suppresses visually repeated spoken cues
Numbered marks | stable@0.3.7 | Several marks on one keyframe are numbered ①② in the text, never on the image; scrawl zoom --mark finds one. | Mark IDs in text and numbered pins in images
Agent context | experiment:agentContext | The summary names what clicks and marks land on, from Accessibility (UI Automation on Windows) and dev-page events. | Opt-in Mac Accessibility titles or descriptions. Imported labels and app context
Text under marks | review:#56 | Reads the text under a mark or drag with Vision when Accessibility can't name it (with agentContext). | Optional local Tesseract via --ocr for unlabeled marks
Apple Speech | stable@0.3.4 | On-device transcription with word times: SpeechAnalyzer on macOS 26, SFSpeechRecognizer on macOS 15. | SFSpeechRecognizer on-device with word timing. No SpeechAnalyzer
Parakeet on device | stable@0.3.6 | Transcribes with Hex's Parakeet model, or downloads Scrawl's own copy (730 MB) at first launch. | Checksum-pinned optional English Parakeet 110M with sherpa-onnx, plus Hex
Hex | stable@0.3.4 | Transcribes with whichever model a running Hex has ready; falls back to Apple Speech if Hex fails. | Local v2 API, estimated times, Apple fallback on narrated Mac recordings
Your own model | stable@0.3.13 | Runs your own program on the audio and reads a JSON transcript from it. | Absolute executable receives the WAV path and returns JSON

## Delivery and routing

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Dev-site captures to their session | stable@0.3.4 | A capture that ends on a localhost dev site goes to that project's newest OpenCode session, and is still copied. | Exact local origin and explicit session or newest matching root at registration. Automatic sends require two opt-ins
/sdk.js page registration | stable@0.3.4 | A dev page that loads Scrawl's /sdk.js names its session or project folder. | Focus registration via /sdk.js. Session or project configured in the receiver
Smart routing | experiment:smartRouting | Weighs more clues (tab, Ghostty pane, window title, transcript) and sends with a 3 s undo, or offers a choice. | Current page registration and 5-second cancel file. No multi-source ranking
Retries | stable@0.3.4 | A send OpenCode didn't take is retried every 15 s, backing off to 30 min, for a day. | Explicit local retry receipts checked by the studio every 15 seconds
Agent on another Mac | stable@0.3.4 | Sends captures to the OpenCode server on another Mac over SSH, copying the bundle there first. | SSH copy and submission via Cueframe on a configured host
Agents on other machines | branch:feat/remote-agents | Syncs captures to remote agent hosts and pastes the remote paths. | Explicit --ssh forwarding. No automatic remote path paste
Safer delivery defaults | review:#27 | Ingest listens on loopback only, automatic delivery becomes opt-in, and pairing changes ask first. | Loopback listener, bearer token and explicit routing

## iPhone

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Cabled iPhone | stable@0.3.4 | Pick iPhone with a phone plugged in: a mirror opens, the phone's own video records with your narration, and ink works over the mirror. | Direct AVFoundation movie output with a separate mirror, Mac microphone and ink. Preview fallback via --mirror-preview. Physical device unverified
ScrawlKit | stable@0.3.4 | A Swift package for your iOS app: a three-finger long press records the app with narration, touches, strokes and events. | CueframeKit Blood XCFramework, ReplayKit gesture, microphone and host touch and stroke hooks. Host supplies events
HTTPS endpoint and outbox | stable@0.3.4 | A setup link can point at an HTTPS endpoint; recordings queue on the phone and upload in the background with retries. | HTTPS submission and persistent pending files. Optional iOS background sessions continue scheduled uploads. Retry timers need an active app
App context | stable@0.3.4 | The app names its screen and adds key/values, which the summary shows beside each keyframe. | Screen and context hooks in the iOS library
Host app hooks | stable@0.3.14 | A team endpoint, a timeline supplement and a submit hook let a host app handle recordings itself. | Host can supply the movie, add events and consume pending files
Pairing link | stable@0.3.4 | scrawl link prints a setup link and QR code with this Mac's Tailscale and LAN addresses; usbApps adds a cabled fallback. | Setup link and QR for supplied endpoint. No network discovery
Import a recording | stable@0.3.4 | scrawl import builds a bundle from an AirDropped .mp4 and its timeline. | Movie or JSON and latest Downloads pair
Headless ingest | stable@0.3.4 | scrawl serve takes ScrawlKit uploads on an always-on Mac without the app running. | Loopback upload receiver plus USB import with devicectl on a trusted development device

## Settings

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Settings window | stable@0.3.4 | General, Recording, Storage, Permissions, Agents & API (Agents on Windows) and About, from the menu's Settings…. | Studio settings panel
Custom shortcuts | stable@0.3.4 | Record new keys for Record and Paste; Scrawl turns down combinations the system or another app uses, and Paste can be turned off. | Editable letter keys, optional Control, conflict feedback, paste toggle
Launch at login | stable@0.3.4 | A switch in General. | Mac ServiceManagement toggle, subject to OS approval
Microphone | stable@0.3.4 | Pick an input with a live level meter; a missing device falls back to the default and says so. | Input selection, fallback and explicit system microphone level check

## Storage and retention

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Keep recordings | stable@0.3.4 | Video and audio go to the Trash after 7 days and whole bundles after 30; Settings › Storage picks 7, 30 days or Forever. | Keep forever by default, or media and bundle schedules of 7/30 and 30/90 days
Hourly cleanup | stable@0.3.14 | Cleanup passes run hourly instead of daily and take zoom/ sheets with the media. | Studio hourly cleanup into local .Trash
Pin a capture | stable@0.3.4 | scrawl pin keeps a capture out of cleanup; scrawl clean --dry-run shows what a pass would do. | Pin and dry-run support
Shrink iPhone video | stable@0.3.4 | A minute after a cabled capture, its video is re-encoded to HEVC at 1600 px (750 MB to 72 MB in one test). | Opt-in one-minute checks for smaller HEVC conversions with original preservation
Choose the captures folder | stable@0.3.14 | Settings › Storage picks where new captures go instead of Application Support; an unusable folder falls back to the built-in one. | Custom location shared by CLI and studio. Missing folder falls back to default

## CLI and agent skill

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Command-line tool | stable@0.3.4 | Settings › Agents & API (Agents on Windows) links scrawl onto PATH and it always runs the app's current copy; Homebrew links it too. | Settings can install a command link to ~/.local/bin on Mac
Agent skill | stable@0.3.4 | bunx skills add kitlangton/scrawl teaches an agent to read a paste and use the CLI; scrawl skill prints it. | Bundled SKILL.md and cueframe skill
scrawl zoom | stable@0.3.4 | A dense sheet of frames around a time, a phrase that was said, or a numbered mark. | Time, phrase or mark
inspect and frames | stable@0.3.4 | Print summary.md, scrawl.json or the marks; pull plain PNGs of a time range. | Summary, manifest, marks and PNG extraction
send and route | stable@0.3.4 | Queue a capture into a session (refusing a different one than recorded without --reroute); see where a URL would route. | Explicit session, project lookup, SSH and focus registration
reprocess | stable@0.3.4 | Rebuild a bundle with the current rules, another transcriber, or an experiment turned on. | Creates a new bundle. Retranscription is an explicit in-place operation
Auto-crop playground | stable@0.3.4 | scrawl autocrop --serve opens sliders that run the real crop on a capture and copy the settings as JSON. | --serve opens a local interactive page with 51 margin positions per frame, computed in Blood. JSON settings can be copied

## Export

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
scrawl export | stable@0.3.4 | One .mp4 with ink, pins and clicks burned in, cropped to the activity, audio in sync; --zoom eases toward clicks and marks. | MP4 with optional ink, clicks, fixed crop, eased activity zoom and HEVC
Export from the menu | experiment:videoExport | Export Last Capture as Video… saves to ~/Movies/Scrawl with progress beside the menu bar icon. | Studio export controls and elapsed processing time

## Install and updates

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
Mac download and Homebrew | stable@0.3.4 | A notarized DMG for Apple silicon, or brew install --cask kitlangton/tap/scrawl. | Ad-hoc signed ZIP and DMG with a local Homebrew cask. No notarization
Automatic updates | stable@0.3.4 | The Mac app updates itself with Sparkle; Check for Updates… is in the menu and Settings › About. | Opt-in upgrades on quit for the standard Homebrew cask installation. Direct downloads use a manual release link
Windows zip | stable@0.3.6 | scrawl.exe for Windows 10 (2004) and later on x64, unsigned, without automatic updates. | Unsigned x64 portable archive
Linux AppImage | branch:feat/linux | AppImages for x86_64 and aarch64 (Ubuntu 24.04+), published by hand as linux-preview-N. | x64 AppImage and tarball
AUR package | review:#81 | yay -S scrawl-linux-bin installs the AppImage with a scrawl command. | Local PKGBUILD supplied. No AUR publication
Welcome tour | stable@0.3.4 | A welcome, an 11 s demo of ⌥⇧S, one permissions checklist and a first capture; it resumes where any quit left it. | Resumable four-step tour, interactive sample, shortcuts and permissions help. No prerecorded shortcut tutorial
Drag-in permission card | stable@0.3.4 | For Screen Recording and Accessibility, a card flies to System Settings so you drag Scrawl into the list. | Separate screen and accessibility panels show the app path and open the matching settings pane. Dragging needs a manual check
Reopens after a grant | stable@0.3.4 | If a Screen Recording grant doesn't reach the running app, Scrawl reopens itself on the same screen. | Each new recording runs its permission check in a fresh process. Reopen the studio manually if requested by macOS

## Platforms

Function | Upstream state | Behavior | Cueframe 0.2.1
---|---|---|---
macOS | stable@0.3.4 | Apple silicon, macOS 15 or later; live transcription and Liquid Glass need macOS 26. | Apple silicon macOS 15+ using AppKit and ScreenCaptureKit
Windows | stable@0.3.6 | Windows 10 (2004) and later on x64: the same app, without the iPhone, export, Sparkle or the tab URL. | Win32 overlay, primary display, region or visible window bounds, configurable hotkeys, gesture logging, screenshots and optional DirectShow audio. Text paste only. No isolated window stream
Linux preview | branch:feat/linux | X11, and GNOME and KDE on Wayland through XWayland; without the iPhone, export, agent context, Sparkle or the tab URL. | Blood desktop, CLI, offline reports and X11 recording. No native Wayland recording or live ink

## Developer tools

The reference source also has internal commands for permission probing, motion scenes, spring tuning, synthetic crop fixtures, timed capture simulation, crop evaluation and window diagnostics. Its public CLI includes app, demo, record, import, devices, retranscribe, reprocess, recover, mic, hex, inspect, frames, zoom, export, clean, pin, autocrop, send, route, preview, link, serve and skill.
