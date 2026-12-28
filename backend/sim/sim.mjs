// Simulated mosque: many fake phones use the real server code at the same
// time while things go wrong on purpose (network drops, AI errors, phones
// that die, people who join late or change language). Some phones recognize the
// speech themselves and send text, some change between sound and text.
//
//   npm run sim                    300 random khutbahs
//   npm run sim -- --runs 50 --seed 7
//   npm run sim -- --only 7-123    repeat one khutbah from a failure report
//
// No AI is called and nothing is paid: speech recognition and translation are
// faked here. The "audio" carries word numbers, so the right result is known
// word for word. Time runs 20x faster than in reality.
import http from "node:http";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { randomUUID } from "node:crypto";

const arg = (name, d) => { const i = process.argv.indexOf(`--${name}`); return i > 0 ? process.argv[i + 1] : d; };
const RUNS = Number(arg("runs", "300")), SEED = Number(arg("seed", "1")), PAR = Number(arg("parallel", "20"));
const ONLY = arg("only", null);
const PORT = 8797, AI_PORT = 8798, BASE = `http://127.0.0.1:${PORT}`;
const WORD = 20;            // ms per spoken word (0.4 s in reality)
const RING = 112;           // a backup phone keeps the last 45 s = 112 words
const MARGIN = 8;           // and sends about 3 s more than what is missing
const HOST_SILENT_MS = 1000, END_FLUSH_MS = 300, HOST_GRACE_MS = 500, NEW_KHUTBAH_MS = 6000, PIECE_CHARS = 200;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Seeded random numbers: the same seed gives the same khutbah and faults. */
function rng(seed) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 2 ** 32; };
}
const LETTERS = "بتثجحخدذرزسشصضطظعغفقكلمن";
/** A different word for every place in every khutbah. */
function wordOf(run, i) {
  let n = run * 5000 + i + 24 ** 4, s = "";
  while (n > 0) { s = LETTERS[n % 24] + s; n = Math.floor(n / 24); }
  return s;
}
const indexOf = (run, w) => { let n = 0; for (const c of w) n = n * 24 + LETTERS.indexOf(c); return n - 24 ** 4 - run * 5000; };

// MARK: Fake AI

const runs = new Map();     // run number -> its plan (faults)
const attempts = new Map(); // how often a request was already made
const hits = (key) => { const n = (attempts.get(key) ?? 0) + 1; attempts.set(key, n); return n; };

function startAI() {
  return new Promise((ready) => {
    http.createServer(async (q, s) => {
      const parts = []; for await (const c of q) parts.push(c);
      const body = Buffer.concat(parts);
      const fail = () => { s.statusCode = 500; s.end("simulated outage"); };
      if (q.url.endsWith("/audio/transcriptions")) {
        const at = body.indexOf("RIFF") + 44;
        const run = body.readInt32LE(at), from = body.readInt32LE(at + 4), to = body.readInt32LE(at + 8);
        const plan = runs.get(run);
        await sleep(30 + plan.hash(from) * 60);
        if (plan.sttFails(from) >= hits(`s${run}:${from}:${to}`)) return fail();
        let text = "";
        for (let i = from; i < to; i++) text += wordOf(run, i) + (plan.sentenceEnd(i) ? ". " : " ");
        return s.end(JSON.stringify({ text: text.trim() }));
      }
      const req = JSON.parse(body), user = JSON.parse(req.messages[1].content), system = req.messages[0].content;
      const answer = (o, usage) => s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(o) } }], usage }));
      if (Array.isArray(user)) { // finished sentences into another language
        const lang = system.match(/into ([A-Za-z]+)/)[1];
        await sleep(50 + 8 * user.length);
        return answer({ t: user.map((x) => `${lang}|${x.en}`) });
      }
      const words = user.pending.replace(/\./g, " ").trim().split(/\s+/);
      const run = Math.floor((indexOf(0, words[0])) / 5000), plan = runs.get(run);
      if (!plan) { s.statusCode = 400; return s.end("unknown khutbah"); }
      await sleep(80 + plan.hash(words.length) * 150);
      if (plan.down || plan.translateFails(indexOf(run, words[0])) >= hits(`t${run}:${words[0]}`)) return fail();
      const pieces = user.pending.split(".").map((x) => x.trim());
      const other = system.match(/same sentence in natural ([A-Za-z]+)/)?.[1];
      let rest = pieces.pop();
      if (user.flush && rest) { pieces.push(rest); rest = ""; }
      answer({ segments: pieces.filter(Boolean).map((a) => ({ arabic: a, english: `EN:${indexOf(run, a.split(" ")[0])}`, isQuran: false, ...(other && plan.hash(a.length) < 0.8 ? { other: `${other}|EN:${indexOf(run, a.split(" ")[0])}` } : {}) })), remainder: rest }, plan.usage);
    }).listen(AI_PORT, "127.0.0.1", ready);
  });
}

// MARK: Real server code, started locally

async function startServer() {
  const dir = mkdtempSync(join(tmpdir(), "khutba-sim-"));
  const env = join(dir, "vars");
  writeFileSync(env, `STT_API_KEY=x\nTRANSLATE_API_KEY=x\nSTT_BASE_URL=http://127.0.0.1:${AI_PORT}\nTRANSLATE_BASE_URL=http://127.0.0.1:${AI_PORT}\nHOST_SILENT_MS=${HOST_SILENT_MS}\nEND_FLUSH_MS=${END_FLUSH_MS}\nHOST_GRACE_MS=${HOST_GRACE_MS}\nNEW_KHUTBAH_MS=${NEW_KHUTBAH_MS}\nPIECE_CHARS=${PIECE_CHARS}\nAI_RETRY_MS=50\nDAILY_BUDGET_USD=100000\nSESSION_BUDGET_USD=0.02\n`);
  const p = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--ip", "127.0.0.1", "--env-file", env, "--persist-to", dir, "--log-level", "error"],
    { stdio: ["ignore", "pipe", "pipe"], detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
  let log = ""; p.stdout.on("data", (d) => (log += d)); p.stderr.on("data", (d) => (log += d));
  for (let i = 0; i < 90; i++) {
    try { if ((await fetch(`${BASE}/health`)).ok) return () => { try { process.kill(-p.pid); } catch { /* gone */ } }; } catch { /* not yet */ }
    await sleep(1000);
  }
  console.error(log); throw new Error("server did not start");
}

// MARK: One phone, behaving like the app (LiveSession, ChunkPipe, SessionClient)

function wav(run, from, to) {
  const b = Buffer.alloc(44 + 3200);
  b.write("RIFF", 0); b.write("WAVEfmt ", 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(16000, 24); b.writeUInt32LE(32000, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write("data", 36); b.writeUInt32LE(3200, 40);
  b.writeInt32LE(run, 44); b.writeInt32LE(from, 48); b.writeInt32LE(to, 52);
  return b;
}

/** What a phone that recognizes the speech itself sends for the same piece. */
const heardBy = (run, c, poor) => ({ text: poor ? "" : Array.from({ length: c.to - c.from }, (_, i) => wordOf(run, c.from + i) + (runs.get(run).sentenceEnd(c.from + i) ? "." : "")).join(" "), sec: ((c.to - c.from) * WORD) / 1000, poor });
const sent = { audio: 0, text: 0, poor: 0, "resent the other way": 0, "duplicates refused": 0, "sound after poor text": 0 };

class Phone {
  constructor(k, name, lang) {
    Object.assign(this, { k, id: `${name}-${k.sid}`, name, lang, segs: [], pending: "", wants: false, uploading: false, queue: [], heard: null, dead: false, silent: false, sounds: [] });
    this.own = k.ways(name);   // sends text (true) or sound at this moment
  }
  open() {
    return new Promise((ok, bad) => {
      const ws = (this.ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${this.k.sid}/ws?device=${this.id}&lang=${this.lang}&canHost=${this.wants ? 1 : 0}`));
      ws.onopen = () => { if (this.wants) this.say({ type: "canHost", value: true }); ok(); };
      ws.onerror = () => bad(new Error("connection refused"));
      ws.onmessage = (e) => { if (ws === this.ws && !this.dead && !this.silent) this.handle(JSON.parse(e.data)); };
      this.beat ??= setInterval(() => { if (!this.silent && !this.dead) this.say({ type: "heartbeat", level: this.wants ? 0.4 : 0 }); }, 250);
    });
  }
  say(o) { try { this.ws.send(JSON.stringify(o)); } catch { /* closed */ } }
  handle(m) {
    if (m.type === "backlog") { this.segs = [...m.segments]; this.pending = m.pending; this.khutbah = m.khutbah; }
    if (m.type === "reset") { this.old = this.segs; this.segs = []; this.pending = ""; this.khutbah = m.khutbah; }
    if (m.type === "segments") this.segs.push(...m.segments);
    // Hopeless sound: the unfinished sentence is given up, nothing else.
    if (m.type === "sound") { this.sounds.push(m.ok); if (!m.ok) this.k.givenUp ??= this.pending; }
    if (m.type === "pending") this.pending = m.arabic;
    if (m.type === "role" && this.wants) this.setUploading(m.role === "host", m.gapMs);
  }
  record() { this.wants = true; this.heard = this.k.now(); this.say({ type: "canHost", value: true }); this.loop ??= this.cutter(); this.up ??= this.uploader(); }
  setUploading(on, gapMs) {
    if (on === this.uploading) return;
    this.uploading = on;
    // Taking over: exactly what is missing comes first, from the own buffer.
    if (on) this.from = Math.max(this.heard, this.k.now() - RING, gapMs === undefined ? 0 : this.k.now() - Math.ceil(gapMs / WORD) - MARGIN);
  }
  cut() {
    const to = this.k.now();
    if (to > this.from) this.queue.push({ id: randomUUID(), from: this.from, to });
    this.from = to;
  }
  async cutter() {
    while (this.wants && !this.dead) {
      const target = 25 + Math.floor(this.k.rand() * 30); // 10 to 22 s of speech
      while (this.wants && !this.dead && !(this.uploading && this.k.now() - this.from >= target)) await sleep(5);
      if (this.wants && !this.dead) this.cut();
    }
  }
  async uploader() {
    while (true) {
      const c = this.queue[0];
      if (!c) { if (this.finished) return; await sleep(5); continue; }
      for (let n = 0; ; n++) {
        const r = await this.post(c);
        if (this.dead) return;
        if (r === 200) {
          // The phone understood nothing: it may still hand in the sound.
          if (c.poor && c.words === false && this.k.mayResend(c)) { c.poor = false; c.own = false; sent["sound after poor text"]++; n = 0; continue; }
          if (c.words !== false) this.k.accepted.push(c);
          break;
        }
        if (r === 409) { this.k.refused.push({ ...c, phone: this.name }); this.setUploading(false); break; }
        if (n > 40) { this.k.refused.push({ ...c, phone: this.name, gaveUp: r }); break; }
        await sleep(Math.min(50 * 2 ** n, 500));
      }
      this.queue.shift();
    }
  }
  async post(c) {
    if (this.dead) return 0;
    if (this.silent || this.offline) return 0;
    const net = this.k.net();
    if (net === "unsent") return 0;
    const own = c.own ?? this.own();
    if (own && c.poor === undefined) c.poor = this.k.poor(c);
    if (own && !c.recognized) { c.recognized = true; await sleep(this.k.slow(c)); } // the phone needs time for it
    if (c.way !== undefined && c.way !== own) sent["resent the other way"]++;
    c.way = own; sent[own ? (c.poor ? "poor" : "text") : "audio"]++;
    try {
      const r = await fetch(`${BASE}/v1/session/${this.k.sid}/${own ? "text" : "audio"}`, { method: "POST", headers: { "x-device-id": this.id, "x-chunk-id": c.id, "x-audio-age-ms": String(Math.max(0, (this.k.now() - c.to) * WORD)) }, body: own ? JSON.stringify(heardBy(this.k.run, c, c.poor)) : wav(this.k.run, c.from, c.to) });
      const a = JSON.parse(await r.text());
      // Did words come in? Known here also when the phone never sees the answer.
      if (r.status === 200) { if (a.duplicate) sent["duplicates refused"]++; else c.words = !a.badSound && !(own && c.poor); }
      if (this.silent) return 0;
      return net === "answerLost" ? 0 : r.status;
    } catch { return 0; }
  }
  /** Stop button: what is left goes out first, then someone else may record. */
  async stop({ oldApp = false } = {}) {
    if (oldApp) this.say({ type: "canHost", value: false });
    const t = this.k.now();
    this.wants = false;
    if (this.uploading) this.cut();
    this.finished = true;
    await this.up;
    if (!oldApp) this.say({ type: "canHost", value: false });
    this.uploading = false; this.loop = this.up = undefined; this.finished = false;
    return this.k.now() - t;
  }
  /** Battery empty: connection closes, nothing more is sent. */
  die() { this.dead = true; this.close(); }
  close() { clearInterval(this.beat); this.beat = undefined; try { this.ws.close(); } catch { /* closed */ } }
}

// MARK: One khutbah

const LANGS = ["en", "de", "tr", "fr", "ur"], LANG_NAMES = { de: "German", tr: "Turkish", fr: "French", ur: "Urdu" };

async function khutbah(seed, run) {
  const rand = rng(seed * 100_003 + run), pick = (a) => a[Math.floor(rand() * a.length)];
  const salt = Math.floor(rand() * 1e9), hash = (n) => rng(salt + n * 7919)();
  const badAI = rand() < 0.5 ? 0.15 : 0, badNet = rand() < 0.5 ? 0.15 : 0;
  const k = {
    run, sid: randomUUID(), rand: rng(salt), accepted: [], refused: [], t0: Date.now(),
    now() { return Math.floor((Date.now() - this.t0) / WORD); },
    netRand: rng(salt + 1),
    net() { const x = this.netRand(); return x < badNet / 2 ? "unsent" : x < badNet ? "answerLost" : "ok"; },
  };
  runs.set(run, {
    hash, sentenceEnd: (i) => hash(i) < 0.12,
    sttFails: (from) => (hash(from + 1e5) < badAI ? 1 + Math.floor(hash(from + 2e5) * 2) : 0),
    translateFails: (w) => (hash(w + 3e5) < badAI ? 1 + Math.floor(hash(w + 4e5) * 2) : 0),
  });
  const story = pick(["calm", "stop", "stopOldApp", "handover", "dies", "goesSilent", "pause", "reconnect", "flaky", "aiDown", "second", "poorSound"]);
  const late = 1 + Math.floor(rand() * 4), length = (story === "poorSound" ? 620 : 220) + Math.floor(rand() * 120);
  const at = async (w) => { while (k.now() < w) await sleep(5); };

  // How the phones send: sound (as always), their own text, or changing between
  // the two every 8 to 32 s because they get too hot and cool down again.
  // (Own random numbers, so that the rest of a khutbah stays the same.)
  const way = rng(salt + 2), kinds = {};
  k.ways = (name) => {
    const kind = (kinds[name] = story === "poorSound" ? "text" : ["sound", "text", "changing"][Math.floor(way() * 3)]);
    const every = 20 + Math.floor(way() * 60), first = way() < 0.5;
    return () => (kind === "changing" ? (Math.floor(k.now() / every) % 2 === 0) === first : kind === "text" && !k.hot);
  };
  k.slow = (c) => 10 + hash(c.from + 5e5) * 150;
  k.poorTime = [60, 480]; // hopeless sound for long, then the phone is moved
  k.poor = (c) => (story === "poorSound" ? c.from >= k.poorTime[0] && c.from < k.poorTime[1]
    : ["calm", "stop", "pause", "reconnect", "aiDown", "second"].includes(story) && hash(c.from + 6e5) < 0.06);
  k.mayResend = (c) => story !== "poorSound" && kinds.host === "changing" && hash(c.from + 7e5) < 0.5;

  const host = new Phone(k, "host", pick(LANGS)), readers = [], all = [host];
  await host.open(); k.t0 = Date.now(); host.record();
  const needsBackup = ["handover", "dies", "goesSilent", "flaky"].includes(story);
  let backup = null;
  const jobs = [];
  if (needsBackup) jobs.push((async () => { await at(20); backup = new Phone(k, "backup", pick(LANGS)); all.push(backup); await backup.open(); backup.record(); })());
  for (let i = 0; i < late; i++) {
    const when = Math.floor(rand() * length * 0.9), lang = pick(LANGS), change = rand() < 0.3 ? pick(LANGS) : null, drop = rand() < 0.3;
    jobs.push((async () => {
      const r = new Phone(k, `reader${i}`, lang); readers.push(r); all.push(r);
      await at(when); await r.open();
      if (change) { await at(when + 30); r.lang = change; r.say({ type: "lang", value: change }); }
      if (drop) { await at(when + 45); r.ws.close(); await sleep(60); await r.open(); }
    })());
  }
  const mid = 90 + Math.floor(rand() * 60);
  let crash = false, last = host, slowHandover = 0;
  jobs.push((async () => {
    await at(mid);
    if (story === "handover") { slowHandover = await host.stop(); last = backup; }
    if (story === "dies") { crash = true; host.die(); last = backup; }
    if (story === "goesSilent") { crash = true; host.silent = true; last = backup; }
    if (story === "pause") { await host.stop(); await sleep(200); host.record(); }
    if (story === "aiDown") { runs.get(run).down = true; await sleep(150 * WORD); runs.get(run).down = false; }
    // A short network drop at the recording phone while a backup phone listens.
    if (story === "flaky") { crash = true; host.offline = true; host.ws.close(); await sleep(60 + rand() * 1200); host.offline = false; await host.open(); }
    // Long silence, then somebody speaks again: a new khutbah.
    if (story === "second") { await host.stop(); await sleep(NEW_KHUTBAH_MS + 600); k.second = k.now(); host.record(); }
    // Every second time the phone is also too hot by then and sends sound.
    if (story === "poorSound" && hash(8e5) < 0.5) { await at(k.poorTime[1] - 20); k.hot = true; }
    if (story === "reconnect") { host.ws.close(); await sleep(100); await host.open(); }
  })());
  await Promise.all(jobs);
  await at(Math.max(length, (k.second ?? 0) + 60));
  if (story === "flaky") { await host.stop(); last = backup; }
  await last.stop({ oldApp: story === "stopOldApp" });
  await sleep(END_FLUSH_MS + 500);

  // MARK: What must be true in the end
  const errors = [], check = new Phone(k, "check", "en");
  await check.open(); await sleep(150);
  // The AI may fail twice on the last sentence too: the server tries again.
  for (let i = 0; i < (story === "aiDown" ? 250 : 150) && check.pending; i++) await sleep(100);
  await sleep(400);
  const wordsOf = (p, withPending) => [...p.segs.map((s) => s.arabic), withPending ? p.pending : ""].join(" ").replace(/\./g, " ").trim().split(/\s+/).filter(Boolean).map((w) => indexOf(run, w));
  const ranges = (a) => a.reduce((o, x) => { const l = o.at(-1); if (l && x === l[1] + 1) l[1] = x; else o.push([x, x]); return o; }, []).map(([a, b]) => (a === b ? `${a}` : `${a}-${b}`)).join(", ");
  const got = wordsOf(check, true), want = new Set();
  for (const c of k.accepted) if (c.from >= (k.second ?? 0)) for (let i = c.from; i < c.to; i++) want.add(i);
  const lost = [...want].sort((a, b) => a - b).filter((i) => !got.includes(i));
  const seen = new Set(), twice = got.filter((x) => seen.has(x) || !seen.add(x));
  // The sentence that was unfinished when the sound got hopeless.
  const givenUp = new Set((k.givenUp ?? "").replace(/\./g, " ").split(/\s+/).filter(Boolean).map((w) => indexOf(run, w)));
  for (let i = lost.length; i--;) if (givenUp.has(lost[i])) lost.splice(i, 1);
  if (story === "poorSound") {
    if (host.sounds.join() !== "false,true") errors.push(`notice about the sound: ${host.sounds.join() || "none"}`);
    if (Math.max(...got) < length - 5) errors.push("the text did not come back when the sound was good again");
    if (got.some((i) => i > k.poorTime[0] + 60 && i < k.poorTime[1])) errors.push("text while nothing was understood");
  } else if (host.sounds.length) errors.push("notice about the sound without a reason");
  if (lost.length) errors.push(`words lost: ${ranges(lost)}`);
  // One or two repeated words at a handover cannot be told apart from normal speech.
  if (twice.length > (needsBackup ? 2 : 0)) errors.push(`words twice: ${ranges(twice)}`);
  if (!twice.length && got.some((x, i) => i && x < got[i - 1])) errors.push("words in the wrong order");
  if (check.pending) errors.push(`last sentence never translated (${check.pending.split(" ").length} words wait)`);
  if (!crash && k.refused.length) errors.push(`recording refused: ${k.refused.map((c) => `${c.phone} ${c.from}-${c.to - 1}`).join(", ")}`);
  if (story === "handover" && slowHandover < RING - 5) {
    const gap = []; for (let i = Math.min(...want); i < Math.max(...want); i++) if (!want.has(i)) gap.push(i);
    if (gap.length) errors.push(`gap at the handover: ${ranges(gap)}`);
  }
  if (story === "flaky") {
    // Nothing the mosque heard may be missing, whoever recorded it.
    const gap = []; for (let i = Math.min(...want); i < Math.max(...want); i++) if (!got.includes(i)) gap.push(i);
    if (gap.length) errors.push(`gap after a network drop: ${ranges(gap)}`);
  }
  if (story === "second") {
    if (got.some((i) => i < k.second)) errors.push("the second khutbah still contains the first");
    if (!host.old?.length) errors.push("phones were not told that a new khutbah began");
  }
  if ((story === "dies" || story === "goesSilent") && Math.max(...want) < length - 5) errors.push("backup phone did not take over");
  const truth = check.segs.map((s) => s.arabic).join("|");
  for (const p of readers) {
    if (p.segs.map((s) => s.arabic).join("|") !== truth) errors.push(`${p.name} (${p.lang}) sees a different text`);
    const wrong = p.segs.filter((s) => s.english !== (p.lang === "en" ? "" : `${LANG_NAMES[p.lang]}|`) + `EN:${indexOf(run, s.arabic.split(" ")[0])}`);
    if (wrong.length) errors.push(`${p.name} (${p.lang}): ${wrong.length} sentences without the right translation`);
  }
  for (const p of [...all, check]) p.close();
  runs.delete(run);
  return { run, story, errors, words: want.size };
}

// MARK: What strangers must never get (checked before every deploy)

async function strangers() {
  const errors = [], post = (path, body, id) => fetch(BASE + path, { method: "POST", headers: id ? { "x-device-id": id } : {}, body: typeof body === "string" ? body : body instanceof Buffer ? body : JSON.stringify(body) });
  // The phone agreed to be counted: otherwise there is no mosque report to look into.
  const at = { lat: 52.51234567, lon: 13.41234567 }, secret = `phone-${randomUUID()}`;
  const { session } = await (await post("/v1/locate", { ...at, create: true, place: "Musterstraße, Berlin", city: "Musterstadt", stats: true }, secret)).json();
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${session}/ws?device=${secret}&canHost=1&stats=1`);
  await new Promise((ok) => (ws.onopen = ok)); await sleep(200);
  const seen = [];
  for (const path of [`/v1/session/${session}/state`, `/v1/nearby?lat=${at.lat}&lon=${at.lon}&km=500`, "/v1/stats", "/v1/public", "/stats", `/s/${session}`]) seen.push([path, await (await fetch(BASE + path)).text()]);
  const r = await fetch(`${BASE}/r/${session}`, { redirect: "manual" }), m = r.headers.get("location")?.split("/").pop();
  if (!m) errors.push("no mosque report"); else seen.push(["mosque report", await (await fetch(`${BASE}/v1/mosque/${m}`)).text()]);
  for (const [path, text] of seen) {
    if (text.includes(secret)) errors.push(`${path} gives away the recording phone's id`);
    if (/52\.51|13\.41/.test(text)) errors.push(`${path} gives away the position`);
    if (text.includes("Musterstra")) errors.push(`${path} gives away the street`);
  }
  if ((await post(`/v1/session/${session}/audio`, wav(1, 0, 20), "stranger")).status !== 409) errors.push("a stranger can send audio");
  const say = (sid, o, id) => post(`/v1/session/${sid}/text`, o, id), some = { text: wordOf(9001, 0), sec: 4, poor: false };
  if ((await say(session, some, "stranger")).status !== 409) errors.push("a stranger can send text");
  if ((await say(session, some)).status !== 409) errors.push("text without a phone's id is taken");
  for (const bad of ["", "{", "[]", { text: "x" }, { text: 1, sec: 1 }, { text: "x", sec: 61 }, { text: "x", sec: 1, poor: 1 }, { text: "x".repeat(4001), sec: 9, poor: false }, { text: "", sec: 1, poor: false, more: "x".repeat(1e6) }]) {
    const r = await say(session, bad, secret);
    if (r.status !== 400) errors.push(`bad text gets ${r.status}: ${JSON.stringify(bad).slice(0, 40)}`);
  }
  if ((await fetch(`${BASE}/v1/session/${session}/text`, { headers: { "x-device-id": secret } })).status !== 404) errors.push("text can be asked for");
  if ((await post(`/v1/session/${session}/end`, "", "stranger")).status !== 409) errors.push("a stranger can end the khutbah");
  if ((await post(`/v1/session/${session}/testmark`, "{}", "stranger")).status !== 403) errors.push("a stranger can start test runs");
  const off = await (await post("/v1/locate", { lat: 10, lon: 10, create: true, place: "X", city: "Berlin <b>", mosque: true, stats: false }, secret)).json();
  const [there] = (await (await post("/v1/locate", { cell: [10, 10] }, "reader")).json()).near;
  if (there?.name !== "X" || there?.city !== "Berlin b") errors.push("readers do not get name and town of the mosque");
  const [street] = (await (await post("/v1/locate", { cell: [52.51, 13.41] }, "reader")).json()).near;
  if (!street || street.name || street.city) errors.push("readers get the name of a place that is no mosque");
  if ((await fetch(`${BASE}/r/${off.session}`, { redirect: "manual" })).status !== 404) errors.push("statistics turned off, but the place was stored");
  // The TV of the mosque keeps one address; it leads to whatever runs there.
  const page = async (path) => { const r = await fetch(BASE + path, { redirect: "manual" }); return [r.status, r.headers.get("location") ?? "", await r.text()]; };
  const { code } = await (await post("/v1/screen", at, secret)).json(), near = await (await post("/v1/screen", { lat: at.lat + 0.0005, lon: at.lon }, "other")).json();
  const far = await (await post("/v1/screen", { lat: at.lat + 0.01, lon: at.lon }, "other")).json();
  if (!/^[0-9A-F]{6}$/.test(code ?? "") || near.code !== code || far.code === code) errors.push(`fixed TV address: ${code}, next to it ${near.code}, elsewhere ${far.code}`);
  const found = await (await fetch(`${BASE}/v1/code?c=${code}`)).json(), empty = await (await fetch(`${BASE}/v1/code?c=${far.code}`)).json();
  if (found.session !== session || !found.live) errors.push("the TV does not find the running khutbah");
  if (empty.session !== null || empty.code !== far.code) errors.push("a TV without a khutbah does not wait");
  if (JSON.stringify(found).match(/52\.51|13\.41/)) errors.push("the TV address gives away the position");
  // A little off on both sides (TV north, phone south), and a khutbah that is over nearby.
  const p2 = { lat: -20.5, lon: 30.5 }, metre = 1 / 111_195, tvc = (await (await post("/v1/screen", { ...p2, acc: 80 }, "tv")).json()).code;
  const dead = (await (await post("/v1/locate", { lat: p2.lat + 60 * metre, lon: p2.lon, create: true, stats: false }, "a")).json()).session;
  const run2 = (await (await post("/v1/locate", { lat: p2.lat - 160 * metre, lon: p2.lon, create: true, stats: false }, "b")).json()).session;
  const ws2 = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${run2}/ws?device=b&canHost=1`);
  await new Promise((ok) => (ws2.onopen = ok)); await sleep(300);
  const far2 = await (await fetch(`${BASE}/v1/code?c=${tvc}`)).json();
  if (dead === run2 || far2.session !== run2 || !far2.live) errors.push("the TV does not find the khutbah 160 m away next to one that is over");
  if ((await (await post("/v1/screen", { session: run2 }, "c")).json()).code === undefined) errors.push("no TV address for a khutbah without location");
  const [st, to] = await page(`/tv/${session.slice(0, 6)}`);
  if (st !== 302 || !to.endsWith(`/tv/${code}`)) errors.push(`the TV address of one khutbah leads to ${st} ${to}`);
  if ((await page(`/j/${code}`))[0] !== 200 || (await page(`/tv/${far.code}`))[0] !== 200) errors.push("the fixed address does not open");
  if ((await page("/s/not-a-khutbah"))[0] !== 404) errors.push("an invented khutbah opens");
  // One khutbah cannot use up everyone's money: long pieces of sound until the limit.
  runs.set(9001, { hash: () => 0, sttFails: () => 0, translateFails: () => 0, sentenceEnd: () => false });
  const big = Buffer.concat([wav(9001, 0, 5), Buffer.alloc(2_900_000)]);
  let n = 0, answer = 200;
  while (answer === 200 && n < 20) { n++; answer = (await post(`/v1/session/${session}/audio`, big, secret)).status; }
  if (answer !== 503 || n < 3 || n > 8) errors.push(`limit of one khutbah: ${n} pieces, then ${answer}`);
  const late = await say(session, some, secret);
  if (late.status !== 503 || (await late.json()).code !== "limit") errors.push("text gets around the limit of one khutbah");
  if ((await post(`/v1/session/${run2}/audio`, wav(9001, 0, 5), "b")).status === 503) errors.push("the limit of one khutbah stops another mosque");
  // Text costs only its translation, and that counts towards the same limit.
  runs.set(9002, { hash: () => 0, sttFails: () => 0, translateFails: () => 0, sentenceEnd: () => true, usage: { prompt_tokens: 10_000, completion_tokens: 8_000 } });
  for (n = 0, answer = 200; answer === 200 && n < 20; n++) answer = (await say(run2, heardBy(9002, { from: n * 9, to: n * 9 + 9 }, false), "b")).status;
  if (answer !== 503 || n < 3 || n > 8) errors.push(`limit of one khutbah with text: ${n} pieces, then ${answer}`);
  ws.close(); ws2.close();
  return errors;
}

await startAI();
const stop = await startServer();
let failed = 0, words = 0, again = 0; const byStory = {};
// Time runs 20 times faster here, so a computer that hangs for 0.3 s takes 6 s
// away from every phone. Such a khutbah proves nothing and is repeated with the
// same seed. Without a hang, a broken khutbah counts at once.
const HANG_MS = 300, hangs = [];
let probing = true;
(async () => {
  while (probing) {
    const t = Date.now();
    try { await fetch(`${BASE}/health`); } catch { /* the server restarts */ }
    await sleep(20);
    if (Date.now() - t > HANG_MS) hangs.push([t, Date.now()]);
  }
})();
try {
  const leaks = ONLY ? [] : await strangers();
  if (leaks.length) { failed++; console.log(`✗ strangers\n    ${leaks.join("\n    ")}`); } else if (!ONLY) console.log("✓ strangers learn and change nothing");
  const list = ONLY ? [ONLY.split("-").map(Number)] : Array.from({ length: RUNS }, (_, i) => [SEED, i + 1]);
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(PAR, list.length) }, async () => {
    while (next < list.length) {
      const [seed, run] = list[next++];
      let r;
      for (let n = 1; ; n++) {
        const t = Date.now();
        try { r = await khutbah(seed, run); } catch (e) { r = { run, story: "?", errors: [String(e.stack ?? e)], words: 0 }; }
        if (!r.errors.length || n === 4 || !hangs.some(([, end]) => end >= t)) break;
        again++;
      }
      const b = (byStory[r.story] ??= [0, 0]); b[1]++; words += r.words;
      if (r.errors.length) { failed++; b[0]++; console.log(`✗ ${seed}-${run} (${r.story})\n    ${r.errors.join("\n    ")}`); }
    }
  }));
} finally { probing = false; stop(); }
if (again) console.log(`the computer hung ${hangs.length} times: ${again} khutbahs repeated`);
console.log(`\n${"story".padEnd(12)} broken / runs`);
for (const [s, [f, n]] of Object.entries(byStory).sort()) console.log(`${s.padEnd(12)} ${f} / ${n}`);
console.log(`\npieces: ${Object.entries(sent).map(([k, n]) => `${n} ${k}`).join(", ")}`);
// The rules above prove nothing about cases that never happened.
if (!ONLY && RUNS >= 100) for (const [k, n] of Object.entries(sent)) if (!n) { failed++; console.log(`✗ never tried: ${k}`); }
console.log(`\n${failed ? "FAILED" : "OK"}: ${failed} of ${Object.values(byStory).reduce((a, b) => a + b[1], 0)} khutbahs broken, ${words} words checked`);
process.exit(failed ? 1 : 0);
