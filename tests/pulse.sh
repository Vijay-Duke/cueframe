#!/bin/bash
# Run inside an isolated Xvfb session against a disposable PulseAudio server.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
sink="cueframe_$$"
module=$(pactl load-module module-null-sink sink_name="$sink")
trap 'kill "$tone" 2>/dev/null || true; pactl unload-module "$module"; rm -rf "$tmp"' EXIT
gst-launch-1.0 -q audiotestsrc is-live=true ! audioconvert ! pulsesink device="$sink" &
tone=$!
export PULSE_SOURCE="$sink.monitor"
"${CUEFRAME_RECORDER:-build/cueframe-linux}" "$tmp" 3 "" default display
ffprobe -v error -show_entries stream=codec_name,duration -of json "$tmp/recording.mp4" > "$tmp/probe.json"
python3 - "$tmp/probe.json" <<'PY'
import json,sys
rows=json.load(open(sys.argv[1]))["streams"]
d={r["codec_name"]:float(r["duration"]) for r in rows}
print(d)
assert 2.75<=d["h264"]<=3.35 and abs(d["h264"]-d["aac"])<.25
PY
ffmpeg -hide_banner -i "$tmp/recording.mp4" -af volumedetect -f null - 2>&1 | awk '/mean_volume:/{print; sound=($(NF-1)>-60)} END{exit !sound}'
