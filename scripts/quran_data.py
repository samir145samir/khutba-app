"""Puts translations from QuranEnc.com into the app and the website.

  python3 scripts/quran_data.py <clone of github.com/risan/quran-json> en ru it ...

quran-json (CC BY-SA 4.0) mirrors QuranEnc word for word. Only what belongs to the
book's layout goes: the number before a verse (the app shows its own) and the marks
of footnotes, which are not shown. The page "Sources and licences" says so. QuranEnc
asks for the version and for the newest one: after a run, set it in QuranIndex.sources
and backend/src/web.ts (tested to be the same). `--clean` only tidies the bundled files.
"""
import json, re, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "Packages/KhutbaCore/Sources/KhutbaCore/Resources"
KEYS = {"en": "english_saheeh", "ru": "russian_rwwad", "it": "italian_rwwad", "ms": "malay_basumayyah",
        "hi": "hindi_omari", "uz": "uzbek_rwwad", "az": "azeri_musayev", "ta": "tamil_omar"}
DIGITS = "0-9০-৯"


def clean(lang, text, ayah):
    text = re.sub(rf"^\s*(\({ayah}\)|{ayah}[.\s])\s*", "", text)
    text = re.sub(rf"\s*\[[{DIGITS}]+\]", "", text)
    if lang == "id":
        text = re.sub(r"(?<=\S)\d+\)", "", text)
    return re.sub(r"\s+", " ", text).strip()


def pack(path, verses):
    assert len(verses) == 6236 and all(verses), path
    c = zlib.compressobj(9, zlib.DEFLATED, -15)
    path.write_bytes(c.compress(json.dumps({"verses": verses}, ensure_ascii=False, separators=(",", ":")).encode()) + c.flush())


def ayahs():
    return [i + 1 for s in json.loads((ROOT / "quran.json").read_text())["surahs"] for i in range(len(s["v"]))]


def main(args):
    if args == ["--clean"]:
        for p in sorted((ROOT / "translations").glob("*.json.z")):
            lang, old = p.name[:2], json.loads(zlib.decompress(p.read_bytes(), -15))["verses"]
            new = [clean(lang, t, a) for t, a in zip(old, ayahs())]
            if new != old:
                pack(p, new)
                print(lang, sum(a != b for a, b in zip(old, new)), "verses tidied")
        return
    source, *langs = args
    for lang in langs:
        book = json.loads((Path(source) / f"data/quranenc/{KEYS[lang]}.json").read_text())
        verses = [clean(lang, v["text"], v["verse"]) for s in sorted(book, key=int) for v in book[s]]
        if lang == "en":   # lies beside the Arabic text
            q = ROOT / "quran.json"
            data = json.loads(q.read_text())
            data["source"] = "Arabic: Uthmani text via QuranEnc.com, packaged by quran-json (CC BY-SA 4.0); English: Noor International Center (Saheeh International) via QuranEnc.com"
            rest = iter(verses)
            for s in data["surahs"]:
                s["v"] = [[ar, next(rest)] for ar, _ in s["v"]]
            assert next(rest, None) is None
            q.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")))
        else:
            pack(ROOT / f"translations/{lang}.json.z", verses)
        print(lang, verses[1])


main(sys.argv[1:])
