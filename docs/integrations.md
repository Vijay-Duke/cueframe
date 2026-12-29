# Working with Cueframe

## Mac command line

After a source build use `build/cueframe`. In the Mac ZIP, keep the `cueframe` launcher next to Cueframe.app. Settings → Install CLI links the app executable into `~/.local/bin` if that name is available. Put the app in its permanent location first.

```sh
cueframe demo --out invite.scrawl
cueframe inspect invite.scrawl --marks
cueframe inspect invite.scrawl --brief Bug
cueframe zoom invite.scrawl --mark 1 --out mark.png
cueframe frames invite.scrawl --from 0:02 --to 0:05 --count 5 --out detail
cueframe report invite.scrawl --select 3,4 --no-narration --out highlights.html
cueframe report invite.scrawl --select 4 --cover 4,0.2,0.32,0.35,0.1 --sheet --out image.png
cueframe export invite.scrawl --zoom --out walkthrough.mp4
```

A cover takes a frame number followed by x, y, width and height in fractions of the cropped image, starting at the top left. Repeat the option to cover additional regions. Open the result and inspect it before sharing. The standalone `cueframe-core report` embeds original PNG data and has no cover tool.

```sh
cueframe doctor
cueframe record --area --duration 15 --silent
cueframe preview latest
cueframe pin latest
cueframe clean --days 7 --dry-run
```

The Mac CLI requests microphone input by default when recording. Use `--silent` for a silent take. The graphical app defaults to silent capture. Timed recording on the portable CLI always omits audio. Use `cueframe mic list` and `cueframe mic set default` to check or reset the input.

In Settings, the default library is `~/Library/Application Support/Cueframe/Captures`. Set `CUEFRAME_HOME` to override it for a process. Optional cleanup moves expired media or whole bundles to Trash. Pin captures you need to keep. An interrupted Mac capture with a readable movie and unfinished manifest can be rebuilt with `cueframe recover PATH`.

## Speech

Use `cueframe speech-model --install` for Apple Speech. For local Hex API v2, prepare a model in Hex, check `cueframe hex status` and use `cueframe retranscribe latest --hex`. The app can fall back to Apple when Hex is unavailable. Hex receives the WAV over loopback. Cueframe estimates times over the whole recording from word lengths.

A custom executable receives one WAV path and writes JSON to standard output. Set its absolute path in Settings or run `cueframe retranscribe latest --command /absolute/path`. Times are in milliseconds. Only use programs you trust with the audio.

```json
{"text":"Click here","segments":[{"t0":420,"t1":980,"text":"Click here"}]}
```

## Coding agents

Run `cueframe skill` to read the included [instructions](../skills/cueframe/SKILL.md). To install with the skills CLI, run `npx skills add Vijay-Duke/cueframe`.

Use the portable CLI to work with local evidence without opening the GUI.

```sh
cueframe-core search invite.scrawl "send"
cueframe-core plan invite.scrawl --mark 1
cueframe-core inspect invite.scrawl --select 4 --no-path --no-narration
```

The Mac client can send a **full** brief and local contact-sheet URI to a specific local OpenCode session. Inspect the proposed request first.

```sh
cueframe send invite.scrawl --session ses_example --dry-run
```

Supply a real session ID and remove `--dry-run` to deliver. A different previously recorded recipient requires `--reroute`. The client uses a local service configuration or port 49374. Override with `CUEFRAME_OPENCODE_PORT` and use `OPENCODE_PASSWORD` for basic authentication. Use `--retry` for eligible failures. The running Mac app checks the outbox every 15 seconds with backoff up to 30 minutes for one day. The app needs access to the same configuration and authentication as the CLI.

### Focused development page

Start the opt-in registration service and specify the exact app origin and recipient you control.

```sh
cueframe dev --origin http://localhost:3000 --session ses_example
```

Include `<script src="http://127.0.0.1:47778/sdk.js"></script>` in the development page only. The script signals focus and blur. Run `cueframe route --registered` while the browser has focus to inspect the current route. A page never chooses the recipient. The registration expires after two seconds without a heartbeat. Stop the server with Control-C.

By default this records the route locally without sending. With `--auto-send`, finishing a **full display** recording from the Mac app while the registered page is active in a supported foreground browser schedules the full brief and contact sheet for that session. Cancel in the review window within five seconds. Delivery includes automatic retries. This mode uses a focus signal that can briefly be stale after switching tabs. Use manual sends when recording private material. Browser security settings may prevent registration.

## iPhone

In an iOS 18+ project, add this repository as a Swift package by revision, link CueframeKit and gate the capture gesture to internal builds. This library re-exports ScrawlKit. Register your app's custom URL scheme for pairing and follow the [pinned iOS integration instructions](https://github.com/kitlangton/scrawl/tree/706ea6e45ac4486781f566e0473e04d8da30101a) for app permissions and host hooks.

```swift
import CueframeKit
import SwiftUI

struct InternalRoot: View {
    var body: some View {
        ContentView().cueframe()
    }
}
```

The Mac receiver only listens on loopback. Use an authenticated TLS reverse proxy you control for a physical phone. Set a random 32–256 character printable ASCII secret as `CUEFRAME_INGEST_TOKEN` for both commands. The link and QR contain this secret. Keep them private.

```sh
cueframe link --scheme yourapp --url https://your-ingest-host.example --qr pairing.png
cueframe serve --port 47777
```

Pass `--transcribe` to the receiver to process audio after ingest. To avoid a server, import an existing movie and timeline with `cueframe import demo.mp4 --timeline demo.json --no-transcribe`. For cabled recording, check `cueframe devices` and choose the connected iPhone from the Record menu.

Settings → Storage can attempt HEVC compression a minute after a new cabled recording while the app is idle. You can also run `cueframe compress-phone PATH`. The conversion checks the new movie duration, audio track count and size. If conversion saves space, the bundle points to the new MP4 and the original MOV goes to Trash. Keep a separate copy if you need the source at full quality.

## Compatibility commands

The advanced `route`, `serve --usb`, `autocrop --serve`, `link` without an explicit base URL, and `send --scrawl` modes call a separate Scrawl executable. Install Scrawl 0.3.15 in Applications or set `SCRAWL_BIN`. Those commands inherit Scrawl's configuration and network behavior.
