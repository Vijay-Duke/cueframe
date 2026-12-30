#!/bin/bash
# Use a fresh DBus session, a synthetic PipeWire source and a private runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
base=$PWD
tmp=$(mktemp -d)
cd "$tmp"
export XDG_RUNTIME_DIR="$tmp" WAYLAND_DISPLAY=wayland-test
trap 'jobs -pr | xargs -r kill 2>/dev/null || true; rm -rf "$tmp"' EXIT
pipewire >pw.log 2>&1 &
for i in {1..50}; do [ -S pipewire-0 ] && break; sleep .1; done
wireplumber >wp.log 2>&1 &
gst-launch-1.0 -q videotestsrc is-live=true ! video/x-raw,format=BGRx,width=640,height=400,framerate=24/1 ! pipewiresink mode=provide stream-properties="props,node.name=cueframetest,media.class=Video/Source" &
/usr/bin/python3 "$base/tests/portal.py" &
for i in {1..100}; do [ -f ready ] && break; sleep .1; done
test -f ready
mkdir screen window cancel
rec="$base/build/cueframe-linux"
timeout 25 "$rec" "$tmp/screen" 3 "" "" display
ffprobe -v error -show_entries stream=width,height,duration screen/recording.mp4
test "$(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0 screen/recording.mp4)" = "640,400"
timeout 25 "$rec" "$tmp/window" 2 "" "" window --still
test "$(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0 window/still.png)" = "640,400"
touch deny
status=0
timeout 10 "$rec" "$tmp/cancel" 2 "" "" display || status=$?
test "$status" = 11
test ! -f cancel/recording.mp4
echo "Portal session, stream, screenshot and cancellation passed"
