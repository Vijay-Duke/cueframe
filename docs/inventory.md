# Scrawl inventory

Baseline [706ea6e](https://github.com/kitlangton/scrawl/tree/706ea6e45ac4486781f566e0473e04d8da30101a). The 83 entries below describe the reference, including proposed changes. See [implementation status](../README.md) for what ships in Cueframe. Adapted from the upstream feature map under the [MIT license](Scrawl-LICENSE).

The second and third columns describe Scrawl. The last column describes Cueframe on macOS unless a platform is specified. Implemented means that the main operation is available. It does not promise identical gestures, algorithms or output. A reference prototype or proposal is included for tracking even if it has never shipped upstream.

## Start a capture

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Record the screen | stable@0.3.4 | Press the shortcut and Scrawl records the display under the pointer once the keys come up, with a red edge glow as the cue. | Hotkey and border on the display under the pointer
scrawl:// links | stable@0.3.15 | Other apps start captures and open Scrawl's windows with scrawl:// links, so a launcher can give each its own hotkey. | Opt-in cueframe:// links
Switch target as it starts | stable@0.3.4 | The capsule opens onto Area · Window · Screen · iPhone for 3.5 s; a chip restarts the capture on that target. | 3.5-second target switch in the Mac capsule
Choose What to Record… | stable@0.3.4 | The menu's picker opens on the pointer's display: drag an area, click a window, or pick Screen or iPhone. | Area selection, window list, display or iPhone
Auto-crop | stable@0.3.4 | Screen captures crop each keyframe to the window or region you worked in; uncropped frames stay in frames-full/. | Implemented
More than one display | stable@0.3.4 | The picker, overlay and capsule follow the pointer between displays; each capture belongs to one display. | Display selected at start. Overlay stays on that display
What to record and Recent Area | review:#69 | A Recording setting picks what the shortcut records, including the last area drawn, reused without another drag. | Configurable default and per-display area memory
Screenshots | branch:proto/screenshots | ⌥⇧4 takes a still of an area, window or screen into a one-frame bundle. | ⌥⇧4 area screenshot, plus window and screen from Record

## While recording

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Draw with ⇧ | stable@0.3.4 | Hold ⇧ and move to draw red ink over any app; it fades after release and is redrawn on the keyframes. | Shift draws. Option-Shift draws a line
Pins | stable@0.3.4 | ⇧-click drops a numbered pin: a brief pulse on screen, a mark on the keyframe. | Shift-click to pin
Undo and cancel | stable@0.3.4 | Undo removes the last stroke; Esc cancels the selection or the capture. | Command-Z and Escape while recording
Clicks pass through | stable@0.3.4 | Clicks, drags and scrolls reach the app underneath and are recorded; keyframes show a ripple. | Implemented
Capsule | stable@0.3.4 | The capsule shows the time with Finish and Cancel on the display in use; on a Mac it's a native Metal panel, black or glass. | Implemented
Own windows left out | stable@0.3.6 | Scrawl's capsule, picker and overlay, and macOS prompts over a Screen or Area capture, stay out of the recording. | Implemented
Lower other audio | stable@0.3.13 | Ramps the output volume down to a set level while recording and back when it ends. | Implemented
Transcribe while recording | experiment:liveTranscribe | Streams the microphone to Apple Speech during the capture, so finishing waits only for the last words. | Not implemented
Straight lines | review:#5 | Hold ⌥⇧ while drawing for a straight line from where the stroke began. | Implemented
SwiftUI capsule | branch:feat/swiftui-pill | A SwiftUI capsule drawn by the helper in place of the Metal one, kept out of captures. | Implemented

## Finishing

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Finish | stable@0.3.4 | Press the shortcut again or Finish; a press within 0.4 s of the start is ignored. | Implemented
Copied, with a Paste chip | stable@0.3.4 | The summary text goes to the clipboard and the capsule shows Copied with a Paste chip; drag the chip onto a window to paste there. | Optional automatic copy or manual copy
Paste the latest capture | stable@0.3.4 | ⌥⇧V pastes the contact sheet and then the summary into the app in front. | PNG and text on one pasteboard
Image and text on one clipboard | experiment:clipboardImage | Copies the contact sheet with the text, so one Ctrl+V attaches the image in a browser or Electron composer. | PNG and text on one pasteboard
Review window | stable@0.3.4 | Open Latest Capture shows the bundle's keyframes and timeline in a window. | Implemented
Recent captures in the menu | experiment:recentCaptures | The menu bar lists the five newest captures with thumbnails; clicking one opens it in the review window, and its clipboard button copies its summary for an agent. | Five recent titles, no thumbnails
Recover unbuilt captures | stable@0.3.12 | A capture whose bundle never got built (the app died first) is built at the next launch. | Implemented
Capture stack | branch:proto/capture-stack | The finished frame flies into a card under the capsule or at the screen edge, to drag, open or send. | Not implemented
Run a command per capture | review:#43 | Runs your own command once each bundle is written, so any agent or script can receive captures. | Not implemented

## What the agent gets

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
The bundle | stable@0.3.4 | A .scrawl folder with contact-sheet.png, frames/, summary.md, scrawl.json, the recording and audio.wav. | Implemented
Contact sheet and frames | stable@0.3.4 | Keyframes in time order, each with a number chip, the ink and click ripples drawn on, and no captions. | Annotated with numbered tiles
Keyframe selection | stable@0.3.4 | Keyframes are cut on marks, clicks, flags and settled screen changes, never on speech pauses: 6 up to 40 s, at most 12. | Ranks gestures, clicks, spoken cues and scene changes. Timing differs
summary.md | stable@0.3.4 | Each keyframe line gives what was done and the words said while it was on screen, split at clause boundaries. | Captions aligned to nearest frame
Spoken cues | stable@0.3.4 | Saying “now”, “here”, “look” or “watch” cuts a keyframe when that screen differs from the ones already chosen. | Word cues when timestamps are available. No image similarity gate
Numbered marks | stable@0.3.7 | Several marks on one keyframe are numbered ①② in the text, never on the image; scrawl zoom --mark finds one. | Text IDs and numbered pin graphics
Agent context | experiment:agentContext | The summary names what clicks and marks land on, from Accessibility (UI Automation on Windows) and dev-page events. | Opt-in Mac Accessibility titles and descriptions, plus imported labels
Text under marks | review:#56 | Reads the text under a mark or drag with Vision when Accessibility can't name it (with agentContext). | Not implemented
Apple Speech | stable@0.3.4 | On-device transcription with word times: SpeechAnalyzer on macOS 26, SFSpeechRecognizer on macOS 15. | Implemented
Parakeet on device | stable@0.3.6 | Transcribes with Hex's Parakeet model, or downloads Scrawl's own copy (730 MB) at first launch. | Via Hex or external program. No built-in model download
Hex | stable@0.3.4 | Transcribes with whichever model a running Hex has ready; falls back to Apple Speech if Hex fails. | Local v2 API, estimated word times, Apple fallback in the app
Your own model | stable@0.3.13 | Runs your own program on the audio and reads a JSON transcript from it. | One executable taking a WAV path

## Delivery and routing

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Dev-site captures to their session | stable@0.3.4 | A capture that ends on a localhost dev site goes to that project's newest OpenCode session, and is still copied. | Opt-in exact origin and session. No project discovery
/sdk.js page registration | stable@0.3.4 | A dev page that loads Scrawl's /sdk.js names its session or project folder. | Focus registration for a configured local development origin
Smart routing | experiment:smartRouting | Weighs more clues (tab, Ghostty pane, window title, transcript) and sends with a 3 s undo, or offers a choice. | Explicit session, browser focus checks and five-second cancellation
Retries | stable@0.3.4 | A send OpenCode didn't take is retried every 15 s, backing off to 30 min, for a day. | Explicit local sends with --retry
Agent on another Mac | stable@0.3.4 | Sends captures to the OpenCode server on another Mac over SSH, copying the bundle there first. | Scrawl send --scrawl
Agents on other machines | branch:feat/remote-agents | Syncs captures to remote agent hosts and pastes the remote paths. | Not implemented
Safer delivery defaults | review:#27 | Ingest listens on loopback only, automatic delivery becomes opt-in, and pairing changes ask first. | Loopback receiver, explicit session send

## iPhone

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Cabled iPhone | stable@0.3.4 | Pick iPhone with a phone plugged in: a mirror opens, the phone's own video records with your narration, and ink works over the mirror. | Pinned Swift mirror, markers and import
ScrawlKit | stable@0.3.4 | A Swift package for your iOS app: a three-finger long press records the app with narration, touches, strokes and events. | CueframeKit via ScrawlKit
HTTPS endpoint and outbox | stable@0.3.4 | A setup link can point at an HTTPS endpoint; recordings queue on the phone and upload in the background with retries. | CueframeKit via ScrawlKit
App context | stable@0.3.4 | The app names its screen and adds key/values, which the summary shows beside each keyframe. | CueframeKit via ScrawlKit
Host app hooks | stable@0.3.14 | A team endpoint, a timeline supplement and a submit hook let a host app handle recordings itself. | CueframeKit via ScrawlKit
Pairing link | stable@0.3.4 | scrawl link prints a setup link and QR code with this Mac's Tailscale and LAN addresses; usbApps adds a cabled fallback. | Link and QR for a supplied URL
Import a recording | stable@0.3.4 | scrawl import builds a bundle from an AirDropped .mp4 and its timeline. | Movie, JSON or latest Downloads pair
Headless ingest | stable@0.3.4 | scrawl serve takes ScrawlKit uploads on an always-on Mac without the app running. | Loopback receiver, USB via Scrawl

## Settings

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Settings window | stable@0.3.4 | General, Recording, Storage, Permissions, Agents & API (Agents on Windows) and About, from the menu's Settings…. | Single grouped settings window
Custom shortcuts | stable@0.3.4 | Record new keys for Record and Paste; Scrawl turns down combinations the system or another app uses, and Paste can be turned off. | Recordable shortcuts, conflict checks and optional paste
Launch at login | stable@0.3.4 | A switch in General. | Implemented
Microphone | stable@0.3.4 | Pick an input with a live level meter; a missing device falls back to the default and says so. | Selection and default fallback

## Storage and retention

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Keep recordings | stable@0.3.4 | Video and audio go to the Trash after 7 days and whole bundles after 30; Settings › Storage picks 7, 30 days or Forever. | Forever by default. Optional 7/30 and 30/90 day schedules
Hourly cleanup | stable@0.3.14 | Cleanup passes run hourly instead of daily and take zoom/ sheets with the media. | Implemented
Pin a capture | stable@0.3.4 | scrawl pin keeps a capture out of cleanup; scrawl clean --dry-run shows what a pass would do. | Implemented
Shrink iPhone video | stable@0.3.4 | A minute after a cabled capture, its video is re-encoded to HEVC at 1600 px (750 MB to 72 MB in one test). | Opt-in after one minute while idle. HEVC up to 1600 px, original to Trash only for smaller output
Choose the captures folder | stable@0.3.14 | Settings › Storage picks where new captures go instead of Application Support; an unusable folder falls back to the built-in one. | Implemented

## CLI and agent skill

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Command-line tool | stable@0.3.4 | Settings › Agents & API (Agents on Windows) links scrawl onto PATH and it always runs the app's current copy; Homebrew links it too. | Install to ~/.local/bin
Agent skill | stable@0.3.4 | bunx skills add kitlangton/scrawl teaches an agent to read a paste and use the CLI; scrawl skill prints it. | Implemented
scrawl zoom | stable@0.3.4 | A dense sheet of frames around a time, a phrase that was said, or a numbered mark. | Implemented
inspect and frames | stable@0.3.4 | Print summary.md, scrawl.json or the marks; pull plain PNGs of a time range. | Implemented
send and route | stable@0.3.4 | Queue a capture into a session (refusing a different one than recorded without --reroute); see where a URL would route. | Explicit local queue, Scrawl for remote
reprocess | stable@0.3.4 | Rebuild a bundle with the current rules, another transcriber, or an experiment turned on. | Implemented
Auto-crop playground | stable@0.3.4 | scrawl autocrop --serve opens sliders that run the real crop on a capture and copy the settings as JSON. | Batch crop, live tuning via Scrawl

## Export

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
scrawl export | stable@0.3.4 | One .mp4 with ink, pins and clicks burned in, cropped to the activity, audio in sync; --zoom eases toward clicks and marks. | Implemented
Export from the menu | experiment:videoExport | Export Last Capture as Video… saves to ~/Movies/Scrawl with progress beside the menu bar icon. | Export menu in the review window

## Install and updates

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
Mac download and Homebrew | stable@0.3.4 | A notarized DMG for Apple silicon, or brew install --cask kitlangton/tap/scrawl. | Ad-hoc signed ZIP
Automatic updates | stable@0.3.4 | The Mac app updates itself with Sparkle; Check for Updates… is in the menu and Settings › About. | Manual release link only
Windows zip | stable@0.3.6 | scrawl.exe for Windows 10 (2004) and later on x64, unsigned, without automatic updates. | Unsigned x64 viewer and command-line tools
Linux AppImage | branch:feat/linux | AppImages for x86_64 and aarch64 (Ubuntu 24.04+), published by hand as linux-preview-N. | x64 CLI archive
AUR package | review:#81 | yay -S scrawl-linux-bin installs the AppImage with a scrawl command. | Not implemented
Welcome tour | stable@0.3.4 | A welcome, an 11 s demo of ⌥⇧S, one permissions checklist and a first capture; it resumes where any quit left it. | Interactive example and permission checks in Settings
Drag-in permission card | stable@0.3.4 | For Screen Recording and Accessibility, a card flies to System Settings so you drag Scrawl into the list. | Draggable Cueframe item in Settings
Reopens after a grant | stable@0.3.4 | If a Screen Recording grant doesn't reach the running app, Scrawl reopens itself on the same screen. | Manual reopen with current capture restored

## Platforms

Function | Upstream state | Behavior | Cueframe 0.1
---|---|---|---
macOS | stable@0.3.4 | Apple silicon, macOS 15 or later; live transcription and Liquid Glass need macOS 26. | Apple silicon on macOS 15+. Live speech preview unavailable
Windows | stable@0.3.6 | Windows 10 (2004) and later on x64: the same app, without the iPhone, export, Sparkle or the tab URL. | Blood viewer and timed FFmpeg desktop recording. No native overlays or audio
Linux preview | branch:feat/linux | X11, and GNOME and KDE on Wayland through XWayland; without the iPhone, export, agent context, Sparkle or the tab URL. | CLI, HTML reports and timed X11 recording via FFmpeg

## Developer tools

The reference source also has internal commands for permission probing, motion scenes, spring tuning, synthetic crop fixtures, timed capture simulation, crop evaluation and window diagnostics. Its public CLI includes app, demo, record, import, devices, retranscribe, reprocess, recover, mic, hex, inspect, frames, zoom, export, clean, pin, autocrop, send, route, preview, link, serve and skill.
