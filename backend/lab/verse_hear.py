"""Audio lab: whole sermons no test has used yet, in the hall, written down by
the phone's own model. For testing the search for Quran verses.
  python verse_hear.py SHARD SHARDS out.json"""
import sys, json, time, random, numpy as np, lab
KNOWN = {"2026-12-04", "2026-07-31", "2026-04-03", "2025-08-01", "2025-04-25", "2024-11-29", *sys.argv[4].split(",")}
shard, shards = int(sys.argv[1]), int(sys.argv[2])
lab.KHUTBAHS = [(f"{y}-01-01", None) for y in range(2022, 2027)]; idx = lab.index(); lab.KHUTBAHS = [("2026-12-04", None), ("2026-07-31", None), ("2026-04-03", None)]
days = sorted(d for d in idx if d not in KNOWN and ("ar", "mp3") in idx[d] and ("ar", "doc") in idx[d])
random.Random(7).shuffle(days); print(len(days), "sermons to choose from", flush=True); out = []
for n, d in enumerate(days[24:48], 24):
    if n % shards != shard: continue
    try:
        ref = lab.reference(lab.docx(lab.get(idx[d][("ar", "doc")]))); y = lab.pcm(lab.get(idx[d][("ar", "mp3")]), 1500); t0 = time.time()
        x = lab.mosque(y / np.sqrt((y ** 2).mean()), lab.ROOMS["hall"], np.random.default_rng(5)); heard = []
        for c, hard, end in lab.chunks(x): heard.append(dict(text=lab.hear(c, "loc:cohere2nano")[0], hard=hard, end=round(end, 1)))
        for h, t in zip(heard, lab.cleaned([h["text"] for h in heard])): h["text"] = t
        out.append(dict(n=n, date=d, sec=round(len(y) / lab.SR), ref=ref, heard=heard)); print(n, d, round(len(y) / lab.SR), "s of sermon in", round(time.time() - t0), "s", flush=True)
    except Exception as e: print(n, d, "FAILED", type(e).__name__, str(e)[:100], flush=True)
    json.dump(out, open(sys.argv[3], "w"), ensure_ascii=False)
