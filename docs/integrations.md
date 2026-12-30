# Working with Cueframe

Run `cueframe --help` to see the command groups. A bundle is a directory ending in `.scrawl`. Use `latest` for the newest saved bundle. The default library is `~/Library/Application Support/Cueframe/Captures`. Settings can select a different directory. Set `CUEFRAME_HOME` to isolate a separate library and its settings.

## Capture on Mac

```sh
cueframe record --duration 30 --area --silent
cueframe record --duration 15 --recent --silent
cueframe record --duration 10 --window pick --labels --ocr
cueframe screenshot --display 1
cueframe mic
cueframe mic watch
cueframe devices
cueframe record --iphone --duration 40
cueframe record --iphone --mirror-preview --duration 40 --silent
```

Click the highlighted window to pick it. Press L for the window list or use `--window list`. Cabled iPhone recording uses a direct AVFoundation movie with a separate preview. The optional `--mirror-preview` path records the mirror window instead. Physical device behavior has not been verified.

The studio starts silent. CLI recording on macOS requests microphone access by default. Use `--silent` to avoid recording narration. The six-second meter reads the selected AVFoundation input without saving audio. Use the Record pane or the mic watch command with --mic ID. Use --live to transcribe microphone buffers during recording. Playback ducking accepts --duck --duck-level 20 for a 20% ceiling and respects manual volume changes. `--mic ID` accepts the first column of the input list. Choose one target per command. Screen recordings keep uncropped frames on disk. `--labels` reads supported Accessibility attributes and `--ocr` uses Vision on Mac and falls back to local Tesseract on unlabeled marks. Each can expose private on-screen text.

Use `--after /absolute/path/to/program` or set `CUEFRAME_AFTER_CAPTURE` to invoke a trusted executable after a successful recording or screenshot. It receives one absolute bundle path. No shell expansion occurs.

When the app is installed, links such as `cueframe://area`, `cueframe://window`, `cueframe://record`, `cueframe://screenshot`, `cueframe://iphone`, `cueframe://screen`, `cueframe://settings`, `cueframe://library` and `cueframe://latest` display a confirmation before acting.

Both cueframe and scrawl schemes accept record-screen, all-in-one, record-area, record-window, record-device, open-latest-capture and open-settings. Append ?tab=agents, general, recording, storage, permissions or about to open a settings pane. Use the Cueframe scheme to avoid ambiguity if both apps are installed.

Enable Capture stack under General for a 12-second floating list of three recent captures. Open, copy, hide or drag the file path. **Send…** opens the selected capture’s Agents pane for review before delivery. Paste latest on Mac uses two paste actions and stops if the clipboard or foreground application changes. Copy in review offers both formats at once. Export latest video writes a full movie to ~/Movies/Cueframe.

## Speech

```sh
cueframe speech-model
cueframe speech-model --parakeet --install
cueframe retranscribe latest --parakeet
cueframe hex status
cueframe retranscribe latest --hex
cueframe retranscribe latest --command /absolute/path/to/transcriber
```

Apple Speech uses on-device recognition when supported for the current locale. Microphone recordings can fall back to Apple Speech if Hex fails. The optional installer on Mac, Windows x64, Linux x64 and Linux ARM64 verifies SHA-256 for the [sherpa-onnx engine](https://github.com/k2-fsa/sherpa-onnx/releases/tag/v2.0.4) and [English Parakeet CTC model](https://github.com/k2-fsa/sherpa-onnx/releases/tag/asr-models) before extraction. The download is about 137 MB and the installed files use about 240 MiB. Those upstream distributions have their own terms. Speech stays on your machine. You can override the installation folder with `CUEFRAME_MODEL_DIR` and point `CUEFRAME_SHERPA` to a compatible executable.

Your own transcriber takes a mono 16 kHz WAV path and prints a UTF-8 JSON object. Times are milliseconds. Set `CUEFRAME_TRANSCRIBER` for a persistent custom selection.

```json
{"text":"Look here","words":[{"text":"Look","t0":500,"t1":750},{"text":"here","t0":800,"t1":1200}]}
```

## Inspection and export

```sh
cueframe inspect latest --marks
cueframe search latest "twice"
cueframe inspect latest --brief Bug --select 4 --no-path
cueframe zoom latest --mark 2
cueframe frames latest --from 0:02 --to 0:04 --count 6 --out detail
cueframe report latest --select 3,4 --no-narration --cover 4,0.2,0.3,0.5,0.1 --out report.html
cueframe report latest --select 4 --sheet --out moment.png
cueframe export latest --zoom --fps 30 --out demo.mp4
cueframe reprocess latest --full --out full.scrawl
cueframe autocrop latest --serve
cueframe autocrop latest --margin 0.2 --out tight.scrawl
cueframe pin latest
cueframe clean --days 7 --dry-run
```

The crop preview writes a local HTML file beside the original full frames and opens it in your browser. Use `--no-open` with `--serve` to return the path only. Full images are visible in this preview. The slider uses the same crop calculations as a rebuild. Copy the JSON margin or supply it with `--margin`.

Use new destination paths. Reprocessing writes another bundle. Retranscription rewrites the current transcript, summary and frames. Repeat `--cover FRAME,x,y,width,height` for additional solid covers. All four coordinates use fractions of the selected frame, measured from top left. Video exports and session delivery use the original bundle. Do not send originals when someone should see only the reviewed images.

Retention is disabled by default. With 7-day retention, media moves to the library’s local `.Trash` after seven days and bundles after 30. With 30-day retention, bundles move after 90 days. The studio checks hourly. The cleaner skips pinned and unfinished work and recently modified manifests. Files in the recovery directory still use disk space.

## OpenCode and development pages

```sh
cueframe send latest --session ses_example --dry-run
cueframe send latest --session ses_example --retry
cueframe route --project "$PWD"
cueframe dev --origin http://localhost:3000 --project "$PWD"
cueframe route
cueframe retry
```

The sender uses the local OpenCode port from its service file or `CUEFRAME_OPENCODE_PORT`. It honors `OPENCODE_PASSWORD` for local authentication. Explicit delivery sends a brief with paths and the original sheet. Use `--reroute` to confirm a change of recipient. A queued retry checks the content digest, port, session, elapsed time and attempt count. The studio polls every 15 seconds. Retry delays grow up to 30 minutes and stop after a day. An ambiguous network failure can produce duplicate delivery.

Add `<script src="http://127.0.0.1:47778/sdk.js"></script>` to a local development page while the receiver is running. Registration is restricted to the configured origin. Supply `--session` instead of `--project` to pin a specific session. The project lookup considers the newest matching unarchived root in the returned list. Project lookup refreshes when the recording ends and before automatic delivery. A stale tab cannot clear a newer tab’s registration. The SDK accepts data-session or data-directory on its script element. Values must agree with the receiver configuration. With --from-page, the page may propose its own destination for manual review only.

~~~sh
cueframe route --explain latest --terminal "$PWD" --title "Editor" --save
cueframe route latest --explain --refresh
cueframe record --duration 30 --smart --silent
~~~

On Mac, enabling both **Suggest sessions** and **Accessibility labels** (record --smart --labels) lets the ranker use the focused window title and its Accessibility document at the end of recording. Some applications omit this information. For localhost and 127.0.0.1 URLs with an explicit port it can match the single listening process’s working directory to an OpenCode project. The lookup runs locally through lsof and skips ambiguous listeners. A local project alone can suggest a session but cannot authorize delivery. Try an explicit lookup with `cueframe route --explain latest --url http://localhost:3000`. The saved ranking excludes these raw hints. Disable either switch to skip automatic collection.

### Optional page and publishing context

To associate a development page’s control names with interactions, start both the dev receiver and the recorder with `--labels`. Add `data-context="labels"` to the SDK script element. The browser reports eligible pointer targets on the active tab. The receiver accepts up to 140 bytes per name and keeps at most 256 recent events in page-events.json. The recorder matches events within 400 ms and preserves existing native labels. Button and link text can contain sensitive data. Leave this off when working with private pages.

On macOS, smart routing with labels enabled can ask Ghostty for the working directory and title of the focused pane. macOS may prompt for Automation access. Declining leaves other hints available. To match reverse proxies, app identifiers and local OpenCode publishing history, create sources.json in ~/Library/Application Support/Cueframe/Routing or the directory set by CUEFRAME_ROUTING_DIR. All fields are optional.

~~~json
{
  "servers": {"https://studio.example.test/reports/": "/absolute/path/to/reports"},
  "apps": {"com.example.Editor": "/absolute/path/to/checkout"},
  "history": "/absolute/path/to/opencode.db"
}
~~~

The longest matching prefix wins. Use a trailing slash for server prefixes. Cueframe checks local HTML for a meta tag named opencode-session, then nested directories for .opencode-session. A configured history database is queried read-only for nearby writes to that directory. Child sessions resolve to their active root. None of these clues grants permission to send.

The ranking considers root sessions, registered page, supplied terminal folder, app, title, URL, viewed session and transcript. It divides shared word clues across matches. A send recommendation needs at least 95 points and a 15-point lead. Review starts at 40. A recorded recipient takes precedence. The optional saved routing.json contains scores, session IDs and reason labels. Use --refresh to recompute. These scores are recommendations. The Mac smart prompt offers up to three matches. Automatic sends still require an approved registration.

For automatic delivery use `--auto-send` on **both** the dev service and the recording command. The sender checks page registration when capture ends and after a five-second cancellation period. Create the printed `cancel-send` file to cancel or switch away from the registered page. On Mac, Esc or a click on the five-second countdown also cancels. The studio Agents pane provides separate switches for recommendations and automatic delivery. Both default to off.

For an explicitly paired SSH host, use `cueframe send latest --session ses_example --ssh user@agent --dry-run` to inspect the destination. Remove `--dry-run` to copy files and run the remote submission. SSH requires strict host key checking and noninteractive authentication. Install Cueframe on the receiving host’s PATH and configure OpenCode there. This transfers the original movie, audio and timeline when present. Do not share a sensitive capture using this command.

Use --ssh HOST --copy-remote without a session to copy the bundle and print a brief using the remote path. --paste-remote additionally pastes the remote brief into the front app on Mac. The copy-only mode does not invoke a remote agent.

## iOS and headless ingest

See [CueframeKit](../ios/README.md). The receiver binds to IPv4 loopback. Set `CUEFRAME_INGEST_TOKEN` to a high-entropy printable secret of 32–256 characters. Provide your own trusted HTTPS reverse proxy to expose the ingest path to a physical phone. Only give the setup link and QR code to the intended recipient. They contain the bearer secret.

```sh
cueframe link --scheme myapp --url https://capture.example.org/ingest --qr setup.png
cueframe serve --port 47777
cueframe usb --app org.example.MyApp --device DEVICE_ID --watch
cueframe usb --from-directory ./phone-outbox
cueframe import movie.mp4 --timeline movie.json
cueframe import latest
```

The last command chooses the most recent MP4 with a matching JSON timeline in Downloads. USB polling uses Xcode’s devicectl and a paired development device. It copies the host app’s `Documents/Cueframe` directory and imports pending files. Source files remain on the device. The ingest service expects `POST /ingest` with a bearer token and a length-delimited binary body. Its first four bytes are the unsigned big-endian length of the UTF-8 JSON timeline. JSON is followed by the MP4. The total limit is 250 MiB. Identical payloads produce one receipt in a library. Receiving defaults to local storage. Explicitly supplying --session to serve or usb requests delivery to that configured local agent. The saved receipt prevents repeated uploads from resending. A queued response means that the local outbox is responsible for retries. With --discover, link also includes detected Tailscale IPv4 and Mac en0/en1 addresses using --https-port (443 by default). Verify that each address belongs to the intended HTTPS proxy and its certificate before sharing a token. Discovery never opens a network listener.
