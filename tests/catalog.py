"""Check the scope of the comparison. This does not certify live behavior."""
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
source = root / "docs/inventory.md"
rows = []
for line in source.read_text(encoding="utf-8").splitlines():
    if " | " not in line or line.startswith("Function |"):
        continue
    name, status, behavior, implementation, evidence = line.split(" | ")
    match = re.fullmatch(r"\[(\d+)\]\(\.\./([^)]*)\) · (.+)", evidence)
    assert match and int(match[1]) == len(rows) + 1, line
    path = (root / match[2]).resolve()
    assert root in path.parents and path.is_file(), path
    assert len(implementation.strip()) > 8, name
    rows.append([name, status, behavior])
assert len(rows) == len({row[0] for row in rows}) == 83
encoded = json.dumps(rows, ensure_ascii=False, separators=(",", ":")).encode()
assert sha256(encoded).hexdigest() == "254a752c2e1dd3873504734abc98afba451695ad0eae05fa968c763d888c76b0"
if len(sys.argv) > 1:
    catalog = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))["features"]
    assert rows == [[item[k] for k in ("name", "status", "says")] for item in catalog]
counts = Counter(re.split(r"[@:]", row[1])[0] for row in rows)
print(f"{len(rows)} reference rows with implementation and check notes", dict(counts))
