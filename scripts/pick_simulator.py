"""Reads `xcrun simctl list devices available -j` from stdin and prints the UDID
of a recent iPhone simulator (prefers a "Pro" model on the newest iOS)."""
import json
import re
import sys

data = json.load(sys.stdin)
best = None
for runtime, devices in data.get("devices", {}).items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devices:
        name = d.get("name", "")
        if not name.startswith("iPhone"):
            continue
        score = (version, "Pro" in name and "Max" not in name, name)
        if best is None or score > best[0]:
            best = (score, d["udid"])
if best is None:
    sys.exit("no iPhone simulator found")
print(best[1])
