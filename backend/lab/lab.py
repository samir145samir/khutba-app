"""Audio lab, part 1: real khutbahs, made to sound like a mosque, through the
same speech recognition model the server uses (Whisper Large v3 Turbo, run
here on the CPU, free of charge).

  python lab.py hear --room hall --mode ar+prompt --out out.json
  python lab.py rooms          acoustic figures of the simulated rooms

The khutbahs (sound, Arabic text, official English translation) are published
by the UAE's Awqaf authority, which holds the copyright. They are downloaded
for each test and never stored in this repository.
"""
import argparse, functools, io, json, os, re, subprocess, zipfile
import numpy as np
from scipy.signal import fftconvolve

SR = 16_000
CDN = "https://cdn.islamic.network/sermons/uae-awqaf"
KHUTBAHS = [("2026-12-04", "Voluntary_Work"), ("2026-07-31", None), ("2026-04-03", None),
            ("2025-08-01", None), ("2025-04-25", None), ("2024-11-29", None)]

# Rooms: size in m, reverberation time, distance phone - loudspeaker,
# murmur and noise below the imam's voice (dB), recording level.
ROOMS = {
    "clean":     None,
    "small":     dict(dim=(9, 12, 3.2), rt=0.8, dist=3, snr=20),
    "hall":      dict(dim=(18, 24, 6), rt=1.5, dist=5, snr=18),
    "bighall":   dict(dim=(25, 32, 9), rt=2.5, dist=7, snr=16),
    "dome":      dict(dim=(30, 35, 14), rt=4.0, dist=9, snr=15),
    "murmur":    dict(dim=(18, 24, 6), rt=1.5, dist=5, snr=6),
    "quiet":     dict(dim=(18, 24, 6), rt=1.5, dist=5, snr=18, level=0.004),
    "far":       dict(dim=(18, 24, 6), rt=1.5, dist=14, snr=12),
}

def get(url):
    r = subprocess.run(["curl", "-sfL", "--retry", "3", "-m", "180", url], capture_output=True)
    if r.returncode: raise RuntimeError(f"download failed: {url}")
    return r.stdout

def index():
    out = {}
    for y in sorted({d[:4] for d, _ in KHUTBAHS}):
        for m in json.loads(get(f"https://sermons.islamic.network/api/uae-awqaf/{y}/friday.json")):
            for s in m["sermons"]:
                out[s["date"]["iso8601"][:10]] = {(e["language"], e["format"]): e["url"] for e in s["editions"]}
    return out

def docx(data):
    x = zipfile.ZipFile(io.BytesIO(data)).read("word/document.xml").decode()
    ps = (("".join(re.findall(r"<w:t(?: [^>]*)?>([^<]*)</w:t>", p))) for p in re.findall(r"<w:p[ >].*?</w:p>", x, flags=re.S))
    return [p.strip() for p in ps if p.strip()]

def pcm(data, seconds):
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "pipe:0", "-t", str(seconds), "-ar", str(SR), "-ac", "1", "-f", "f32le", "pipe:1"],
                       input=data, capture_output=True, check=True)
    return np.frombuffer(r.stdout, "f4").copy()

HEADING = re.compile(r"^\s*(ال)?خ?طبه (ال)?(اولي|ثانيه)\s*$")
def norm(t):
    """Same spelling for text and recognition: no vowel signs, one alif ..."""
    t = t.lower()
    t = re.sub(r"[\u064B-\u065F\u0670\u0640\u06D6-\u06ED]", "", t)
    t = re.sub("[أإآٱ]", "ا", t).replace("ى", "ي").replace("ة", "ه").replace("ؤ", "و").replace("ئ", "ي")
    return " ".join(re.sub(r"[^\u0621-\u064Aa-zA-Z\u0600-\u06FF ]|[،؛؟٪٫٬٠-٩۰-۹]", " ", t).split())

def reference(paragraphs):
    ps = [p for p in paragraphs if not HEADING.match(norm(p))]
    return re.sub(r"\(\s*\d*\s*\)", " ", " ".join(ps))

def errors(ref, hyp):
    """Word errors against the beginning of `ref` that fits best (we only play
    the first minutes). Returns errors by kind and the words of ref used."""
    r, h = norm(ref).split(), norm(hyp).split()
    D = np.zeros((len(r) + 1, len(h) + 1), int)
    D[:, 0] = np.arange(len(r) + 1); D[0, :] = np.arange(len(h) + 1)
    for i in range(1, len(r) + 1):
        for j in range(1, len(h) + 1):
            D[i, j] = min(D[i - 1, j - 1] + (r[i - 1] != h[j - 1]), D[i - 1, j] + 1, D[i, j - 1] + 1)
    i, j = int(np.argmin(D[:, -1])), len(h)
    n, sub, dele, ins = i, 0, 0, 0
    while i or j:
        if i and j and D[i, j] == D[i - 1, j - 1] + (r[i - 1] != h[j - 1]): sub += r[i - 1] != h[j - 1]; i -= 1; j -= 1
        elif i and D[i, j] == D[i - 1, j] + 1: dele += 1; i -= 1
        else: ins += 1; j -= 1
    return dict(words=n, sub=int(sub), dele=dele, ins=ins)

# MARK: Mosque

@functools.lru_cache(None)
def rir(dim, rt, dist):
    """Four loudspeakers on the walls, the phone at a sitting person's knee."""
    import pyroomacoustics as pra
    a, order = pra.inverse_sabine(rt, dim)
    room = pra.ShoeBox(dim, fs=SR, materials=pra.Material(a), max_order=min(order, 12), ray_tracing=True, air_absorption=True)
    room.set_ray_tracing(receiver_radius=0.5, n_rays=20000, energy_thres=1e-7)
    w, l, _ = dim; h = min(3.0, dim[2] - 0.3)
    near = np.array([0.3, l * 0.45, h])
    for p in ([0.3, l * 0.45, h], [w - 0.3, l * 0.45, h], [0.3, l * 0.9, h], [w - 0.3, l * 0.9, h]): room.add_source(p)
    dx = min(np.sqrt(max(dist ** 2 - (h - 0.7) ** 2, 0.5)), w - 1)
    room.add_microphone([near[0] + dx, near[1] + 0.4, 0.7])
    room.compute_rir()
    hs = room.rir[0]; n = max(map(len, hs)); out = np.zeros(n)
    for x in hs: out[:len(x)] += x
    return out / np.abs(out).max()

def figures(h):
    """Clarity C50 (dB; above 0: well understandable) and reverberation time."""
    d = int(np.argmax(np.abs(h) > 0.2 * np.abs(h).max())); e = h[d:] ** 2; k = int(.05 * SR)
    s = np.cumsum(e[::-1])[::-1]; db = 10 * np.log10(s / s[0] + 1e-12)
    a, b = np.argmax(db < -5), np.argmax(db < -25)
    return round(float(10 * np.log10(e[:k].sum() / e[k:].sum())), 1), round(3 * (b - a) / SR, 2)

@functools.lru_cache(None)
def talkers():
    idx = index()
    return [pcm(get(idx[d][(l, "mp3")]), 240)[SR * 20:] for d, _ in KHUTBAHS[:3] for l in ("en", "ur") if (l, "mp3") in idx[d]]

def babble(n, rng):
    """Many people talking at once: pieces of the English and Urdu editions."""
    src = talkers()
    out = np.zeros(n)
    for _ in range(14):
        x = src[rng.integers(len(src))]; x = np.roll(x, rng.integers(len(x)))
        out += np.resize(x, n) / (np.sqrt((x ** 2).mean()) + 1e-6)
    return out / np.sqrt((out ** 2).mean())

def mosque(x, room, rng):
    if room is None: return (x * (0.06 / np.sqrt((x ** 2).mean()))).astype("f4")
    y = fftconvolve(x, rir(room["dim"], room["rt"], room["dist"]))[:len(x)]
    y /= np.sqrt((y ** 2).mean())
    hum = np.fft.irfft(np.fft.rfft(rng.standard_normal(len(y))) / np.sqrt(np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 60)), len(y))
    noise = babble(len(y), rng) + 0.4 * hum / np.sqrt((hum ** 2).mean())
    noise /= np.sqrt((noise ** 2).mean())
    return ((y + noise * 10 ** (-room["snr"] / 20)) * room.get("level", 0.06)).astype("f4")

# MARK: The app's cutting (SpeechChunker.swift, line by line)

def chunks(x, min_s=10, max_s=22, pause_s=0.6):
    F, buf, silent, voiced, levels, out = 480, [], 0, 0, [], []
    for i in range(0, len(x) - F + 1, F):
        f = x[i:i + F]; rms = float(np.sqrt((f ** 2).mean()))
        levels = (levels + [rms])[-100:]
        noise = sorted(levels)[len(levels) // 10] if len(levels) > 10 else rms
        buf.append(f)
        if rms > max(noise * 2, 0.004): voiced += 1; silent = 0
        else: silent += 1
        sec = len(buf) * F / SR
        if voiced == 0 and sec > 2: buf = buf[-10:]; continue
        if (sec >= min_s and silent >= int(pause_s / 0.03)) or sec >= max_s:
            if voiced >= 10: out.append((np.concatenate(buf), silent < int(pause_s / 0.03), i / SR))
            buf, voiced, silent = [], 0, 0
    if voiced >= 10: out.append((np.concatenate(buf), False, len(x) / SR))
    return out

PROMPT = None
def server_prompt():
    global PROMPT
    if PROMPT is None:
        src = open(__file__.replace("lab/lab.py", "src/providers.ts"), encoding="utf8").read()
        PROMPT = "".join(re.findall(r'"([^"]*)"', re.search(r"WHISPER_PROMPT =(.*?);", src, re.S)[1]))
    return PROMPT

_model = None
def dereverb(x):
    """Weighted prediction error: removes the late echo of one microphone."""
    from nara_wpe.wpe import wpe
    from nara_wpe.utils import stft, istft
    Y = stft(x[None].astype("f8"), 512, 128).transpose(2, 0, 1)
    Z = wpe(Y, taps=12, delay=3, iterations=3)
    return istft(Z.transpose(1, 2, 0), 512, 128)[0][:len(x)].astype("f4")

PER_MINUTE = {"gpt-transcribe": 0.0045, "gpt-4o-mini-transcribe": 0.003, "gpt-4o-transcribe": 0.006}
spent = 0.0
def paid(x, model, prompt, lang="ar"):
    """OpenAI's recognizers; stops at LAB_BUDGET_USD."""
    global spent
    import wave, tempfile
    spent += len(x) / SR / 60 * PER_MINUTE[model]
    if spent > float(os.environ.get("LAB_BUDGET_USD") or 0.1): raise SystemExit(f"budget reached ({spent:.3f} $)")
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        with wave.open(f.name, "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
        c = ["curl", "-s", "-m", "45", "--retry", "2", "--retry-max-time", "60", "https://api.openai.com/v1/audio/transcriptions", "-H", "@-", "-F", f"file=@{f.name}", "-F", f"model={model}", *(["-F", f"language={lang}"] if lang else []), "-F", "response_format=json", "-F", "include[]=logprobs"]
        if prompt: c += ["--form-string", f"prompt={prompt}"]
        r = subprocess.run(c, input=f"Authorization: Bearer {os.environ['OPENAI_API_KEY']}\n", capture_output=True, text=True).stdout
    try:
        o = json.loads(r); lp = [t["logprob"] for t in o.get("logprobs") or []]
        paid.sure = round(sum(lp) / len(lp), 3) if lp else None   # how sure the recognizer is
        return o["text"]
    except Exception: print("API:", r[:300], flush=True); return ""

# Models small enough for a new iPhone, run here on the CPU at full precision.
LOCAL = {"cohere2": "CohereLabs/cohere-transcribe-2.0", "cohere2nano": "CohereLabs/cohere-transcribe-2.0-nano",
         "audar-turbo": "audarai/Audar-ASR-V1-Turbo", "audar-flash": "audarai/Audar-ASR-V1-Flash",
         "qwen17": "Qwen/Qwen3-ASR-1.7B", "audar-edge": "audarai/Audar-ASR-V2-Edge"}
def local(x, name):
    global _model
    repo = LOCAL[name]
    if name.startswith("cohere"):
        import torch
        from transformers import AutoModelForSpeechSeq2Seq, AutoProcessor
        if _model is None: _model = (AutoProcessor.from_pretrained(repo), AutoModelForSpeechSeq2Seq.from_pretrained(repo, dtype=torch.float32).eval())
        proc, m = _model
        i = proc.apply_transcription_request(x, language="ar").to(m.device, dtype=m.dtype)
        with torch.inference_mode(): o = m.generate(**i, max_new_tokens=300)
        return proc.decode(o, skip_special_tokens=True, audio_chunk_index=i["audio_chunk_index"])[0]
    if name == "audar-edge":
        import sys
        if _model is None:
            sys.path.insert(0, os.environ["EDGE_DIR"])
            from edge import load
            _model = load("cpu")
        return _model.transcribe(x, mode="ar", num_beams=4)["text"]
    import torch
    from qwen_asr import Qwen3ASRModel
    if _model is None: _model = Qwen3ASRModel.from_pretrained(repo, dtype=torch.float32, device_map="cpu", max_inference_batch_size=1, max_new_tokens=300)
    return _model.transcribe(audio=(x, SR), language="Arabic")[0].text

def hear(x, mode, before=""):
    """mode, parts joined by "+": "auto" (the app's default setting) or "ar";
    prompt = the server's vocabulary hint; ctx = also what was heard just
    before; wpe = echo removed first."""
    global _model
    if mode.startswith("loc:"): return local(x, mode[4:]), "ar"
    if mode.startswith("api:"):
        m, _, rest = mode[4:].partition("+")
        return paid(x, m, server_prompt() if "prompt" in rest else None, None if "auto" in rest else "ar"), "-"
    from faster_whisper import WhisperModel
    if _model is None: _model = WhisperModel("large-v3" if "lv3" in mode else "large-v3-turbo", device="cpu", compute_type="int8")
    if "wpe" in mode: x = dereverb(x)
    prompt = server_prompt() if "prompt" in mode else None
    if "ctx" in mode and before: prompt = " ".join(before.split()[-60:])
    segs, info = _model.transcribe(x, language=None if mode.startswith("auto") else "ar", beam_size=5,
                                   initial_prompt=prompt, condition_on_previous_text=False)
    return " ".join(s.text.strip() for s in segs), info.language

def cleaned(texts):
    """The server's own filter (cleanTranscript in providers.ts)."""
    js = "import { cleanTranscript } from './src/providers.ts'; let s=''; for await (const c of process.stdin) s+=c; console.log(JSON.stringify(JSON.parse(s).map(cleanTranscript)))"
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    r = subprocess.run(["node", "--experimental-strip-types", "--input-type=module", "-e", js], input=json.dumps(texts), capture_output=True, text=True, cwd=here, check=True)
    return json.loads(r.stdout)

# MARK: Sounds without an imam: nothing may be "translated" here

ESC = "https://raw.githubusercontent.com/karolpiczak/ESC-50/master"
def nonspeech(rng):
    meta = [l.split(",") for l in get(f"{ESC}/meta/esc50.csv").decode().splitlines()[1:]]
    def sound(kind, n=12):
        fs = [m[0] for m in meta if m[3] == kind][:n]
        return np.concatenate([pcm(get(f"{ESC}/audio/{f}"), 5) for f in fs])
    level = lambda x, a=0.03: x * (a / (np.sqrt((x ** 2).mean()) + 1e-9))
    out = {"silence with room noise": level(rng.standard_normal(SR * 60), 0.002), "murmur": level(babble(SR * 60, rng)),
           "murmur, quiet": level(babble(SR * 60, rng), 0.008)}
    for k in ("coughing", "crying_baby", "footsteps", "door_wood_creaks", "wind", "clapping", "vacuum_cleaner"): out[k] = level(sound(k))
    return {k: v.astype("f4") for k, v in out.items()}

if __name__ == "__main__":
    p = argparse.ArgumentParser(); p.add_argument("what"); p.add_argument("--room", default="clean"); p.add_argument("--mode", default="ar+prompt")
    p.add_argument("--seconds", type=int, default=300); p.add_argument("--n", type=int, default=len(KHUTBAHS)); p.add_argument("--out"); p.add_argument("--skip", type=int, default=0)
    p.add_argument("--spoken", default="ar", help="ar, en, or mixed: first half Arabic, then English")
    a = p.parse_args(); rng = np.random.default_rng(5)
    if a.what == "rooms":
        for k, r in ROOMS.items():
            if r: print(f"{k:8s} C50 {figures(rir(r['dim'], r['rt'], r['dist']))[0]:5} dB, measured reverberation {figures(rir(r['dim'], r['rt'], r['dist']))[1]} s, distance {r['dist']} m, murmur -{r['snr']} dB")
    if a.what == "hear":
        idx, res = index(), []
        for d, _ in KHUTBAHS[a.skip:a.skip + a.n]:
            e = idx[d]; dry = lambda l, t: (lambda y: y / np.sqrt((y ** 2).mean()))(pcm(get(e[(l, "mp3")]), t))
            half = a.seconds // 2
            sound = np.concatenate([dry("ar", half), dry("en", half + 60)[60 * SR:]]) if a.spoken == "mixed" else dry(a.spoken, a.seconds)
            x = mosque(sound, ROOMS[a.room], rng)
            ref, en = reference(docx(get(e[("ar", "doc")]))), docx(get(e[("en", "doc")]))
            import time; t0 = time.time()
            cs = chunks(x, 18, 29) if "long" in a.mode else chunks(x); heard = []
            for c, hard, end in cs:
                t, lang = hear(c, a.mode, heard[-1]["text"] if heard else ""); heard.append(dict(text=t, lp=getattr(paid, "sure", None), lang=lang, hard=hard, end=round(end, 1), sec=round(len(c) / SR, 1)))
            for h, t in zip(heard, cleaned([h["text"] for h in heard])): h["text"] = t
            if a.spoken == "en": ref = " ".join(en)
            if a.spoken == "mixed":
                for h in heard: print(f"   {h['end']:6} {'Arabic' if re.search('[\u0621-\u064A]', h['text']) else 'Latin '} {len(h['text'].split())} words", flush=True)
                heard_ar = [h for h in heard if h["end"] <= half + 15]
            er = errors(ref, " ".join(h["text"] for h in (heard_ar if a.spoken == "mixed" else heard)))
            wer = (er["sub"] + er["dele"] + er["ins"]) / max(er["words"], 1)
            print(f"{a.room:8s} {a.mode:10s} {d} WER {wer:6.1%} of {er['words']} words  (wrong {er['sub']}, missing {er['dele']}, extra {er['ins']})  chunks {len(cs)}, {(time.time() - t0) / a.seconds:.2f}x of the time spoken, cut mid-speech {sum(h for _, h, _ in cs)}, languages {sorted({h['lang'] for h in heard})}", flush=True)
            res.append(dict(date=d, room=a.room, mode=a.mode, **er, wer=wer, heard=heard, ref=ref, en=en))
        w = sum(r["words"] for r in res); print(f"TOTAL {a.room} {a.mode}: WER {sum(r['sub'] + r['dele'] + r['ins'] for r in res) / w:.1%} ({w} words)" + (f", first three sermons {sum(r['sub'] + r['dele'] + r['ins'] for r in res[:3]) / sum(r['words'] for r in res[:3]):.1%}" if len(res) > 3 else ""))
        if a.out: json.dump(res, open(a.out, "w"), ensure_ascii=False)
        if spent: print(f"spent {spent:.3f} $")
    if a.what == "detect":
        # Can the language of the sermon be told from the sound alone?
        from faster_whisper import WhisperModel
        m = WhisperModel("large-v3-turbo", device="cpu", compute_type="int8"); idx, res = index(), []
        for lang in ("ar", "en", "ur"):
            for d, _ in KHUTBAHS:
                if (lang, "mp3") not in idx[d]: continue
                got = [m.detect_language(c)[:2] for c, _, _ in chunks(mosque(pcm(get(idx[d][(lang, "mp3")]), a.seconds), ROOMS[a.room], rng))]
                print(f"{a.room:8s} spoken {lang} {d}: " + " ".join(f"{l}{p:.2f}" for l, p in got), flush=True); res.append(dict(lang=lang, date=d, room=a.room, got=got))
        if a.out: json.dump(res, open(a.out, "w"))
    if a.what == "noise":
        res = []
        for k, x in nonspeech(rng).items():
            cs = chunks(x); raw = [hear(c, a.mode)[0] for c, _, _ in cs]; left = cleaned(raw)
            print(f"{a.mode:10s} {k:26s} sent to the AI {len(cs)}, invented text {sum(bool(t) for t in raw)}, after the filter {sum(bool(t) for t in left)}", flush=True)
            res.append(dict(sound=k, mode=a.mode, sent=len(cs), raw=raw, left=left))
        if a.out: json.dump(res, open(a.out, "w"), ensure_ascii=False)
