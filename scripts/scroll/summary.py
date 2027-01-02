"""Turns the measurements of the scroll test into summary.json and summary.md.
  python3 scripts/scroll/summary.py <output folder>"""
import bisect
import json
import pathlib
import subprocess
import sys

out = pathlib.Path(sys.argv[1])


def numbers(frames):
    """Gaps between the frames of the page; the page's own share is 'work'. 'late' is the part of the time (%)
    in which a frame took longer than 34 ms. More than a second is a stall of the machine: the plain page has them too."""
    gaps = sorted(f[1] for f in frames if f[1] <= 1000)
    if not gaps:
        return None
    pick = lambda p: gaps[min(len(gaps) - 1, int(len(gaps) * p))]
    time = sum(gaps)
    return {"seconds": round(time / 1000, 1), "fps": round(len(gaps) / time * 1000, 1), "median": pick(.5), "p95": pick(.95), "longest": gaps[-1],
            "over34": sum(g > 34 for g in gaps), "over50": sum(g > 50 for g in gaps), "over100": sum(g > 100 for g in gaps),
            "late": round(sum(g for g in gaps if g > 34) / time * 100, 1), "stalls": len(frames) - len(gaps), "workMedian": sorted(f[3] for f in frames)[len(frames) // 2], "workLongest": max(f[3] for f in frames)}


def summarise(file):
    lines = [json.loads(line) for line in open(file)]
    video = next((e["video"] for e in lines if "video" in e), None)
    marks = [e for e in lines if "mark" in e]
    logs = [e for e in lines if "page" in e]
    if not logs:
        return {"error": "the page never answered"}
    pages = list(dict.fromkeys(e["page"] for e in logs))
    info = next(e["info"] for e in reversed(logs) if e["info"])
    frames = sorted(f for e in logs for f in e["frames"])
    events = sorted((x for e in logs for x in e["events"]), key=lambda x: x["t"])
    high = max(e["state"]["max"] for e in logs)
    times = [f[0] for f in frames]

    # Moving: the page stood elsewhere within the last 150 ms.
    moving, changed = [], -1e18
    for before, f in zip(frames, frames[1:]):
        if f[2] != before[2]:
            changed = f[0]
        if f[0] - changed <= 150:
            moving.append(f)

    moved = {id(f) for f in moving}

    # One entry per swipe: how far it went, how late the page followed, and every step in the wrong direction.
    swipes, touches, names, hits = [], [x for x in events if x["type"] == "touch"], [m["t"] for m in marks], {}
    for i, touch in enumerate(touches):
        m = bisect.bisect_right(names, touch["t"]) - 1
        if m < 0:
            continue
        name, count = marks[m]["mark"], hits.get(m, 0)
        hits[m] = count + 1
        end = min([touch["t"] + 4000] + [x["t"] for x in touches[i + 1:i + 2]] + [t for t in names[m + 1:m + 2]])
        own = frames[bisect.bisect_left(times, touch["t"]):bisect.bisect_left(times, end)]
        if not own:
            continue
        up = count % 2 if name == "flicks-turn" else "up" in name.split("-")[:2]
        sign, y = (-1 if up else 1), touch["y"]
        far = max((f[2] - y) * sign for f in own)
        first = next((f[0] for f in own if (f[2] - y) * sign > 0), None)
        back = [[b[0], b[2], a[2]] for b, a in zip(own, own[1:]) if (a[2] - b[2]) * sign < -3 and 5 < a[2] < high - 120 and 5 < b[2] < high - 120]
        s = {"name": name, "way": "up" if up else "down", "on": touch["on"], "t": touch["t"], "from": y, "moved": far, "startsAfter": first and first - touch["t"], **{k: v for k, v in (numbers(own) or {}).items() if k in ("longest", "over34", "over50")}}
        if far < 60 and (y < high - 60 if sign > 0 else y > 60):
            s["problem"] = "the page did not follow"
        if back:
            s["back"] = back[:5]
        swipes.append(s)

    swipes += [{"name": e["mark"], "problem": "no touch arrived"} for i, e in enumerate(marks) if i not in hits]

    parts = []
    middle = lambda f: f[2] + info["h"] / 2
    for i, (title, top) in enumerate(info["parts"]):
        low = info["parts"][i + 1][1] if i + 1 < len(info["parts"]) else 1e9
        n = numbers([f for f in moving if top <= middle(f) < low])
        if n:
            parts.append({"part": title, "top": top, **n})

    result = {"device": {k: info[k] for k in ("w", "h", "dpr", "dark", "agent")}, "pageHeight": high + info["h"], "opened": len(pages),
              "moving": numbers(moving), "still": numbers([f for f in frames if id(f) not in moved]),
              "parts": parts, "swipes": swipes, "events": [x for x in events if x["type"] != "touch"]}

    # What the screen showed: the video has one picture for each change.
    pts, film = file.with_suffix(".pts"), file.with_suffix(".mp4")
    if video and marks and pts.exists():
        shown = [video + float(p) * 1000 for p in pts.read_text().split()]
        result["blank"] = blank(film, shown, marks[0]["t"], marks[-1]["t"] + 5000, video) if film.exists() else None
    return result


def blank(film, shown, start, end, video):
    """Times in which more than 60 % of the screen was one empty area: Safari had not painted it yet."""
    w, h = 100, 200
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(film), "-vf", f"scale={w}:{h},format=gray", "-fps_mode", "passthrough", "-f", "rawvideo", "-"], capture_output=True).stdout
    found = []
    for i in range(min(len(raw) // (w * h), len(shown) - 1)):
        if not start < shown[i] < end:
            continue
        rows, most, now = range(18, 180), 0, 0  # without the bars of the phone and of Safari
        for y in rows:
            row = raw[(i * h + y) * w + 3:(i * h + y) * w + 94]
            now = now + 1 if max(row) - min(row) < 14 else 0
            most = max(most, now)
        if most > .6 * len(rows):
            if found and shown[i] - found[-1]["end"] < 150:
                found[-1].update(end=shown[i + 1], empty=max(found[-1]["empty"], round(most / len(rows) * 100)))
            else:
                found.append({"start": shown[i], "end": shown[i + 1], "empty": round(most / len(rows) * 100)})
    return [{"video": round((f["start"] - video) / 1000, 2), "ms": round(f["end"] - f["start"]), "empty": f["empty"]} for f in found]


runs = {f.stem: summarise(f) for f in sorted(out.glob("*.jsonl"))}
(out / "summary.json").write_text(json.dumps(runs, indent=1, ensure_ascii=False))

md = ["# Scrolling in Safari", "", "Times in ms. 'plain' is a page with only text: what this machine can do at best.", "",
      "| run | fps moving | median | p95 | longest | >34 | >50 | late % | stalls | page code median/longest | blank times / ms |", "|---|---|---|---|---|---|---|---|---|---|---|"]
for name, r in runs.items():
    if not r.get("moving"):
        md.append(f"| {name} | {r.get('error', 'never moved')} |")
        continue
    m, b = r["moving"], r.get("blank")
    md.append(f"| {name} | {m['fps']} | {m['median']} | {m['p95']} | {m['longest']} | {m['over34']} | {m['over50']} | {m['late']} | {m['stalls']} | {m['workMedian']}/{m['workLongest']} | {'?' if b is None else f"{len(b)} / {sum(x['ms'] for x in b)}"} |")
for name, r in runs.items():
    if not r.get("moving"):
        continue
    md += ["", f"## {name}", "", f"{r['device']['w']} x {r['device']['h']}, page {r['pageHeight']} px high, opened {r['opened']} time(s)", "", "| part (while moving) | seconds | fps | p95 | longest | >34 | >50 | late % |", "|---|---|---|---|---|---|---|---|"]
    md += [f"| {p['part']} | {p['seconds']} | {p['fps']} | {p['p95']} | {p['longest']} | {p['over34']} | {p['over50']} | {p['late']} |" for p in r["parts"]]
    bad = [s for s in r["swipes"] if "problem" in s or "back" in s]
    md += ["", f"Swipes: {len(r['swipes'])}, with a problem: {len(bad)}"] + [f"- {s['name']} at {s.get('from')}: {s.get('problem') or 'jumped back ' + str(s['back'])}" for s in bad]
    md += ["", "Blank screen (see the video):"] + [f"- at {b['video']} s for {b['ms']} ms, {b['empty']} % empty" for b in r.get("blank") or []]
    seen = {}
    sizes = [x["h"] for x in r["events"] if x["type"] == "resize"]
    for x in (x for x in r["events"] if x["type"] != "resize"):
        key = x.get("text") or f"{x.get('what')}: {x.get('from')} -> {x.get('to')}"
        seen[(x["type"], key)] = seen.get((x["type"], key), 0) + 1
    md += ["", f"The bars of Safari changed the height of the window {len(sizes)} times" + (f" ({min(sizes)} to {max(sizes)})" if sizes else ""), "", "Events:"] + [f"- {n} x {t}: {k}" for (t, k), n in list(seen.items())[:40]]
(out / "summary.md").write_text("\n".join(md) + "\n")
print("\n".join(md))
