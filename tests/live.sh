#!/bin/bash
# This records only a test window we create. No microphone or display capture.
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
bin=${CUEFRAME_DIR:-build}
"$bin/cueframe-apple" locked || { echo "Live test requires an unlocked macOS session" >&2; exit 77; }
"$bin/cueframe-apple" fixture "$dir/window" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for i in {1..100}; do
    [ -s "$dir/window" ] && break
    sleep 0.1
done
id=$(cat "$dir/window")
[[ $id =~ ^[0-9]+$ ]]
export CUEFRAME_HOME="$dir/captures"
"$bin/cueframe" record --window "$id" --duration 3 --silent
"$bin/cueframe" inspect latest --json > "$dir/result.json"
python3 - "$dir/result.json" <<'PY'
import sys, json
doc=json.load(open(sys.argv[1]))
assert doc['target']['mode']=='window'
assert 2000 <= doc['durationMs'] <= 5000
assert len(doc['keyframes']) >= 2
assert 'audio' not in doc
print('Window recording passed',doc['durationMs'], 'ms', len(doc['keyframes']),'frames')
PY
still=$("$bin/cueframe" screenshot --window "$id")
"$bin/cueframe" verify "$still"
python3 - "$still" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
doc = json.loads((root/"scrawl.json").read_text())
assert doc['target']['mode'] == 'window'
assert len(doc['keyframes']) == 1
assert "video" not in doc and "audio" not in doc
assert (root/doc['keyframes'][0]['file']).is_file()
print("Single-window screenshot passed")
PY
