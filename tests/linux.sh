#!/bin/bash
# Always run this inside an isolated Xvfb display.
set -euo pipefail
unset WAYLAND_DISPLAY
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CUEFRAME_HOME="$tmp"
bin=build/cueframe-linux
mkdir "$tmp/ipc"
path="$tmp/ipc/action"
build/cueframe-panel "$path" "$PWD/assets/cueframe.png" &
panel=$!
cp assets/cueframe.png "$path.png"
printf 'Two formats' > "$path.clip"
for i in {1..100}; do [ -f "$path.ready" ] && break; sleep .1; done
test -f "$path.ready"
test "$(xclip -selection clipboard -o)" = 'Two formats'
xclip -selection clipboard -t image/png -o > "$tmp/copied.png"
ffprobe -v error "$tmp/copied.png"
for pair in s:record v:paste 4:quick; do
  xdotool key "alt+shift+${pair%:*}"
  for i in {1..20}; do [ -f "$path" ] && break; sleep .1; done
  test "$(cat "$path")" = "${pair#*:}"
  rm "$path"
done
rm -r "$tmp/ipc"
wait "$panel"
mkdir "$tmp"/{ink,area,window,cancel,fixture}
"$bin" "$tmp/fixture" 2 "" "" fixture
ffprobe -v error "$tmp/fixture/recording.mp4"
"$bin" "$tmp/ink" 10 "" "" display &
pid=$!
for i in {1..100}; do
  [ -s "$tmp/ink/unfinished.json" ] && break
  sleep .1
done
xdotool mousemove 100 100 click 1 sleep .10 keydown Shift_L mousemove 120 120 sleep .08 mousemove 145 150 sleep .1 keyup Shift_L sleep .15 keydown Shift_L click 1 sleep .10 sleep .12 keyup Shift_L sleep .1
xdotool keydown Alt_L keydown Shift_L keydown m sleep .1 keyup m keyup Shift_L keyup Alt_L sleep .2 keydown F8 sleep .1 keyup F8
wait "$pid"
python3 - "$tmp/ink/unfinished.json" <<'PY'
import sys,json
doc=json.load(open(sys.argv[1]))
assert 400<doc["durationMs"]<9500 and doc['flags'] and doc['cursor'] and doc["events"],doc
assert any(s["pin"] for s in doc["strokes"]) and any(len(s["pts"])>=6 for s in doc["strokes"]),doc
PY
"$bin" "$tmp/area" 2 "" "" region --still &
pid=$!
sleep .5
xdotool mousemove 40 50 mousedown 1 sleep .1 mousemove 440 350 sleep .1 mouseup 1
wait "$pid"
test "$(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0 "$tmp/area/still.png")" = "400,300"
xclock -geometry 240x180+20+20 &
clockpid=$!
sleep .35
"$bin" "$tmp/window" 2 "" "" window --still &
pid=$!
sleep .5
xdotool mousemove 80 80 mousedown 1 sleep .1 mouseup 1
wait "$pid"
kill "$clockpid"
test "$(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0 "$tmp/window/still.png")" = "240,180"
"$bin" "$tmp/cancel" 3 "" "" display &
pid=$!
sleep .7
xdotool keydown Escape sleep .2 keyup Escape
status=0
wait "$pid" || status=$?
test "$status" = 11
if [ -x build/cueframe ]; then
  build/cueframe record --duration 3 --silent --out "$tmp/proof.scrawl"
  build/cueframe verify "$tmp/proof.scrawl"
  build/cueframe screenshot --silent --out "$tmp/shot.scrawl"
  build/cueframe verify "$tmp/shot.scrawl"
fi
