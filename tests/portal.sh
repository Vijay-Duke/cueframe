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
if [ -n "${DISPLAY:-}" ]; then
    mkdir draw
    "$rec" "$tmp/draw" 9 "$tmp/end" "" display &
    pid=$!
    for _ in {1..140}; do [ -s draw/unfinished.json ] && break; sleep .05; done
    test -s draw/unfinished.json
    printf ink >end.action
    sleep .2
    xdotool mousemove 140 180 mousedown 1 sleep .1 mousemove 230 200 sleep .2 mouseup 1 sleep .1
    xdotool mousemove 150 210 mousedown 1 sleep .1 mouseup 1 sleep .15
    printf mark >end.action
    sleep .2
    printf ink >end.action
    sleep .2
    touch end
    wait "$pid"
    python3 - <<'PY'
import json
doc=json.load(open('draw/unfinished.json'))
assert any(s['pin'] for s in doc['strokes']),doc
assert any(len(s['pts'])>=6 for s in doc['strokes']),doc
assert len(doc['flags'])==1,doc
PY
    echo "Portal capture with interactive drawing, pin, and flag passed"
fi
touch hold
timeout 6 "$rec" "$tmp/cancel" 2 "$tmp/abort" "" display &
pid=$!
for _ in {1..70}; do [ -f waiting ] && break; sleep .05; done
test -f waiting
touch abort
status=0
wait "$pid" || status=$?
test "$status" = 11
test ! -f cancel/recording.mp4
rm hold
touch deny
status=0
timeout 10 "$rec" "$tmp/cancel" 2 "" "" display || status=$?
test "$status" = 11
test ! -f cancel/recording.mp4
echo "Portal session, stream, screenshot and cancellation passed"
