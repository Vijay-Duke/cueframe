#!/bin/bash
# Uses only the model's own recognition fixtures. Set CUEFRAME_MODEL_DIR first.
set -euo pipefail
: "${CUEFRAME_MODEL_DIR:?Set the folder containing the installed Parakeet model}"
bin=${CUEFRAME_BIN:-build/cueframe}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CUEFRAME_HOME="$tmp/library"
for n in 0 1; do
    file="$tmp/test$n.mp4"
    out="$tmp/test$n.scrawl"
    wav=("$CUEFRAME_MODEL_DIR"/*/test_wavs/"$n.wav")
    duration=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "${wav[0]}")
    ffmpeg -v error -f lavfi -i color=c=blue:s=320x180:r=10 -i "${wav[0]}" -t "$duration" \
        -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest "$file"
    "$bin" import "$file" --out "$out" --parakeet
    "$bin" verify "$out"
    python3 - "$out/scrawl.json" "$n" <<'PY'
import json, sys
data=json.load(open(sys.argv[1]))
speech=data["transcript"]
words=speech["words"]
assert "parakeet" in speech["source"] and speech["text"].strip()
if sys.argv[2]=="1":
    assert speech["text"].strip().lower().rstrip(".")=="i love you" and len(words)==3
else:
    assert len(words)>=20
assert all(0<=w["t0"]<=w["t1"]<=data["durationMs"] for w in words)
assert all(a["t0"]<=b["t0"] for a,b in zip(words,words[1:]))
print(len(words),"timed words")
PY
done
