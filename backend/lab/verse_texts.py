"""Audio lab: the written text of every sermon since 2018 (nothing is heard).
For counting false finds in free text and supplications."""
import json, sys, lab
from concurrent.futures import ThreadPoolExecutor
lab.KHUTBAHS = [(f"{y}-01-01", None) for y in range(2018, 2027)]; idx = lab.index()
def one(d):
    try: return dict(date=d, ps=lab.docx(lab.get(idx[d][("ar", "doc")])))
    except Exception: return None
with ThreadPoolExecutor(8) as p: out = [x for x in p.map(one, sorted(d for d in idx if ("ar", "doc") in idx[d])) if x]
print(len(out), "sermons with text"); json.dump(out, open(sys.argv[1], "w"), ensure_ascii=False)
