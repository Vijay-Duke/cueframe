"""Confirm that the actual simulator product and desktop ingest agree."""
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
payload = (root/"take.pending").read_bytes()
size = int.from_bytes(payload[:4], 'big')
timeline = json.loads(payload[4:4+size])
assert payload[4+size:] == (root/"take.mp4").read_bytes()
assert timeline["app"] == "Mobile checkout"
assert timeline["context"] == {"cart":"two"}
assert timeline["screens"][0]["name"] == "Checkout"
assert timeline["events"][0]["label"] == "Submit"
assert [t["phase"] for t in timeline["touches"]] == ["down","up"]
assert len(timeline["strokes"][0]["points"]) == 2
assert len(timeline["markers"]) == 1
