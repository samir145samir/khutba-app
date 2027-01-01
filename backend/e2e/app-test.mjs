// The real app in the iPhone simulator listens to a khutbah from a file
// instead of the microphone (App/Sources/AppTest.swift), against the real
// server code. The "speech" is a series of tone words, each one different, so
// this script can read the audio that arrives and knows every missing word.
//
//   node app-test.mjs <simulator UDID> [scenario ...]
//   node app-test.mjs selftest        check the tone words without a simulator
import http from "node:http";
import net from "node:net";
import fs from "node:fs";
import path from "node:path";
import { execFileSync, spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";

const BID = "app.khutbalive.ios", WORKER = 8897, AI = 8898, FRONT = 8899;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const here = path.dirname(fileURLToPath(import.meta.url));
const tmp = mkdtempSync(path.join(tmpdir(), "khutba-app-"));

// MARK: Tone words. Word n = three tones that encode n. 0.42 s + 0.08 s gap,
// after every 10th word a pause of 0.8 s (end of the sentence).
const WORD = 0.42, GAP = 0.08, PAUSE = 0.8, PER = 10;
const tones = (n) => [400 + (n % 25) * 100, 3000 + (Math.floor(n / 25) % 25) * 100, 5600 + (Math.floor(n / 625) % 10) * 150];
const startOf = (n) => n * (WORD + GAP) + Math.floor(n / PER) * PAUSE;
const endsSentence = (n) => n % PER === PER - 1;

function speechFile(seconds, rate) {
  const file = path.join(tmp, `speech-${seconds}-${rate}.wav`);
  const n = Math.floor(seconds * rate), pcm = Buffer.alloc(44 + n * 2);
  pcm.write("RIFF", 0); pcm.writeUInt32LE(36 + n * 2, 4); pcm.write("WAVEfmt ", 8); pcm.writeUInt32LE(16, 16);
  pcm.writeUInt16LE(1, 20); pcm.writeUInt16LE(1, 22); pcm.writeUInt32LE(rate, 24); pcm.writeUInt32LE(rate * 2, 28);
  pcm.writeUInt16LE(2, 32); pcm.writeUInt16LE(16, 34); pcm.write("data", 36); pcm.writeUInt32LE(n * 2, 40);
  for (let w = 0; startOf(w) + WORD < seconds; w++) {
    const f = tones(w), from = Math.round(startOf(w) * rate), len = Math.round(WORD * rate);
    for (let i = 0; i < len; i++) {
      const edge = Math.min(1, i / (0.01 * rate), (len - i) / (0.01 * rate));
      const v = f.reduce((s, x) => s + Math.sin((2 * Math.PI * x * i) / rate), 0) * 0.09 * edge;
      pcm.writeInt16LE(Math.round(v * 32767), 44 + (from + i) * 2);
    }
  }
  fs.writeFileSync(file, pcm);
  return file;
}

/** The words in a 16 kHz recording, in order. Cut-off pieces are skipped. */
function hear(pcm) {
  const R = 16000, F = 160, n = Math.floor(pcm.length / 2), x = new Float32Array(n);
  for (let i = 0; i < n; i++) x[i] = pcm.readInt16LE(i * 2) / 32768;
  const loud = []; // 10 ms frames
  for (let i = 0; i + F <= n; i += F) { let s = 0; for (let j = 0; j < F; j++) s += x[i + j] ** 2; loud.push(Math.sqrt(s / F) > 0.02); }
  const power = (from, len, f) => { const c = 2 * Math.cos((2 * Math.PI * f) / R); let a = 0, b = 0; for (let i = 0; i < len; i++) { const t = x[from + i] + c * a - b; b = a; a = t; } return a * a + b * b - c * a * b; };
  const best = (from, len, base, step, count) => { let k = 0, p = -1; for (let i = 0; i < count; i++) { const q = power(from, len, base + i * step); if (q > p) { p = q; k = i; } } return k; };
  const words = [];
  for (let i = 0; i < loud.length;) {
    if (!loud[i]) { i++; continue; }
    let j = i; while (j < loud.length && (loud[j] || loud[j + 1])) j++;
    if (j - i >= 25) { // at least 0.25 s of the word
      const len = 3200, from = Math.round(((i + j) / 2) * F - len / 2);
      words.push(best(from, len, 400, 100, 25) + 25 * best(from, len, 3000, 100, 25) + 625 * best(from, len, 5600, 150, 10));
    }
    i = j;
  }
  return words;
}

// MARK: Fake AI: reads the tone words, "translates" finished sentences

const LETTERS = "بتثجحخدذرزسشصضطظعغفقكلمن";
const spell = (n) => { let v = n + 24 ** 3, s = ""; while (v > 0) { s = LETTERS[v % 24] + s; v = Math.floor(v / 24); } return s; };
const read = (w) => [...w].reduce((n, c) => n * 24 + LETTERS.indexOf(c), 0) - 24 ** 3;
const wordsOf = (text) => text.replace(/\./g, " ").trim().split(/\s+/).filter(Boolean).map(read);
let aiDown = false;

http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  const body = Buffer.concat(parts);
  await sleep(80);
  if (aiDown) { s.statusCode = 500; return s.end("simulated outage"); }
  if (q.url.endsWith("/audio/transcriptions")) {
    const at = body.indexOf("RIFF"), len = body.readUInt32LE(at + 40);
    return s.end(JSON.stringify({ text: hear(body.subarray(at + 44, at + 44 + len)).map((n) => spell(n) + (endsSentence(n) ? "." : "")).join(" ") }));
  }
  const answer = (o) => s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(o) } }] })), said = JSON.parse(body).messages;
  if (said[0].content.startsWith("You summarize")) return answer({ title: "Test", summary: "Test.", keyPoints: [] });
  const user = JSON.parse(said[1].content);
  if (Array.isArray(user)) return answer({ t: user.map((x) => `T ${x.en}`) });
  const pieces = user.pending.split(".").map((x) => x.trim());
  let rest = pieces.pop();
  if (user.flush && rest) { pieces.push(rest); rest = ""; }
  answer({ segments: pieces.filter(Boolean).map((a) => ({ arabic: a, english: `S${read(a.split(" ")[0])}`, isQuran: false })), remainder: rest });
}).listen(AI, "127.0.0.1");

// MARK: Internet between the app and the server, can be cut

let offline = false; const lines = new Set();
net.createServer((app) => {
  if (offline) return app.destroy();
  const srv = net.connect(WORKER, "127.0.0.1");
  for (const x of [app, srv]) { lines.add(x); x.on("error", () => {}); x.on("close", () => { lines.delete(x); app.destroy(); srv.destroy(); }); }
  app.pipe(srv); srv.pipe(app);
}).listen(FRONT, "127.0.0.1");
const cut = (on) => { offline = on; if (on) for (const x of lines) x.destroy(); };

async function startServer() {
  const vars = path.join(tmp, "vars");
  writeFileSync(vars, `STT_API_KEY=x\nTRANSLATE_API_KEY=x\nSTT_BASE_URL=http://127.0.0.1:${AI}\nTRANSLATE_BASE_URL=http://127.0.0.1:${AI}\nDAILY_BUDGET_USD=100000\n`);
  const p = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(WORKER), "--inspector-port", "9339", "--ip", "127.0.0.1", "--env-file", vars, "--persist-to", tmp, "--log-level", "error"],
    { cwd: path.join(here, ".."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
  for (let i = 0; i < 90; i++) {
    try { if ((await fetch(`http://127.0.0.1:${WORKER}/health`)).ok) return () => { try { process.kill(-p.pid); } catch { /* gone */ } }; } catch { /* not yet */ }
    await sleep(1000);
  }
  throw new Error("server did not start");
}

/** Another phone at the same place (reader or backup). */
class Phone {
  constructor(sid, id, canHost = false) {
    this.segs = []; this.pending = ""; this.roles = [];
    this.ws = new WebSocket(`ws://127.0.0.1:${WORKER}/v1/session/${sid}/ws?device=${id}&lang=en&canHost=${canHost ? 1 : 0}`);
    this.ws.onmessage = (e) => {
      const m = JSON.parse(e.data);
      if (m.type === "backlog") { this.segs = [...m.segments]; this.pending = m.pending; }
      if (m.type === "segments") this.segs.push(...m.segments);
      if (m.type === "pending") this.pending = m.arabic;
      if (m.type === "role") this.roles.push([Date.now(), m.role]);
    };
    this.beat = setInterval(() => { try { this.ws.send('{"type":"heartbeat","level":0.1}'); } catch { /* closed */ } }, 5000);
  }
  get words() { return wordsOf([...this.segs.map((s) => s.arabic), this.pending].join(" ")); }
  close() { clearInterval(this.beat); this.ws.close(); }
}

// MARK: Scenarios (times in seconds of audio)

const SCENARIOS = {
  /** Start, talk, Stop in the middle of a sentence. */
  normal: { seconds: 150, speed: 4, stop: 118 },
  /** The app is opened and started without internet: nothing may be lost. */
  offlineStart: { seconds: 210, speed: 4, stop: 180, offlineFor: 14_000 },
  /** AI fails, later the internet is gone for a while. */
  outage: { seconds: 210, speed: 4, stop: 180, async during(at) { await at(40); aiDown = true; await sleep(4000); aiDown = false; await at(90); cut(true); await sleep(8000); cut(false); } },
  /** AirPods: iOS stops the audio engine. */
  airpods: { seconds: 150, speed: 4, stop: 120, args: ["-testRouteAt", "50"], gaps: [[50, 54]] },
  /** A call of 25 s. */
  call: { seconds: 180, speed: 4, stop: 150, args: ["-testCallAt", "50", "-testCallFor", "25"], gaps: [[50, 79]] },
  /** Same, but iOS never reports the end of the call. */
  callLost: { seconds: 180, speed: 4, stop: 150, args: ["-testCallAt", "50", "-testCallFor", "25", "-testCallLost", "YES"], gaps: [[50, 97]] },
  /** During a call a second phone takes over; when it leaves, the app goes on. */
  callBackup: { seconds: 260, speed: 4, stop: 230, args: ["-testCallAt", "50", "-testCallFor", "25"], backup: true, gaps: [[50, 170]] },
  /** The Pause button for 60 s (15 s by the clock): nothing said meanwhile may arrive, all the rest must. */
  pause: { seconds: 240, speed: 4, stop: 210, args: ["-testPauseAt", "50", "-testPauseFor", "60"], gaps: [[50, 110]], silent: [53, 107] },
  /** A whole khutbah. Faster than this, a slow Mac falls behind and the end is missing. */
  long: { seconds: 45 * 60, speed: 6, rate: 24000, stop: 45 * 60 - 20 },
};

async function scenario(udid, name) {
  const sc = SCENARIOS[name], sid = `app-${name}-${Date.now()}`.toLowerCase(), errors = [];
  const simctl = (...a) => execFileSync("xcrun", ["simctl", ...a], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
  const wav = speechFile(sc.seconds, sc.rate ?? 48000);
  const reader = new Phone(sid, `reader-${sid}`);
  try { simctl("terminate", udid, BID); } catch { /* not running */ }
  if (sc.offlineFor) { cut(true); setTimeout(() => cut(false), sc.offlineFor); }
  const out = simctl("launch", udid, BID, "-skipOnboarding", "-backendURL", `http://127.0.0.1:${FRONT}`, "-sessionID", sid,
    "-testAudio", wav, "-testSpeed", String(sc.speed), "-testStopAt", String(sc.stop), "-testSound", "YES", ...(sc.args ?? []));
  const pid = out.trim().split(": ")[1];
  // The recording starts when the app becomes the recording phone.
  const state = async () => (await fetch(`http://127.0.0.1:${WORKER}/v1/session/${sid}/state`)).json();
  let t0 = 0;
  for (let i = 0; i < 600 && !t0; i++) { if ((await state()).recording) t0 = Date.now(); else await sleep(100); }
  if (!t0) { reader.close(); return ["the app never started recording"]; }
  const at = (s) => sleep(Math.max(0, t0 + (s / sc.speed) * 1000 - Date.now()));
  const memory = () => { try { return Math.round(Number(execFileSync("ps", ["-o", "rss=", "-p", pid], { encoding: "utf8" })) / 1024); } catch { return 0; } };

  // How far the text is behind the speech: a slow machine falls behind step by
  // step, a stall stops at one word.
  const lags = [], heard = () => startOf(Math.max(0, ...reader.words)) + WORD;
  const watch = setInterval(() => { const now = Math.min(sc.stop, ((Date.now() - t0) / 1000) * sc.speed); lags.push(`${Math.round(now)}:${Math.round(now - heard())}`); }, 20_000);

  let backup = null;
  const jobs = [sc.during?.(at)];
  if (sc.backup) jobs.push((async () => {
    await at(20); backup = new Phone(sid, `backup-${sid}`, true);
    await at(110);
    if (backup.roles.at(-1)?.[1] !== "host") errors.push("the backup phone did not take over during the call");
    backup.close();
  })());
  await at(Math.min(60, sc.stop / 2)); const memStart = memory();
  await at(sc.stop - 5); const memEnd = memory();
  if (!memEnd) errors.push("the app crashed");
  await Promise.all(jobs);
  await at(sc.stop);

  const heardAll = Math.max(0, ...Array.from({ length: 6000 }, (_, n) => n).filter((n) => startOf(n) + WORD < sc.stop - 1.5));
  for (let i = 0; i < 80 && !(reader.words.includes(heardAll) && !reader.pending); i++) await sleep(500);
  const got = reader.words, allowed = (n) => (sc.gaps ?? []).some(([a, b]) => startOf(n) + WORD > a - 1 && startOf(n) < b + 1);
  const missing = []; for (let n = 0; n <= heardAll; n++) if (!got.includes(n) && !allowed(n)) missing.push(n);
  if (missing.length) errors.push(`words missing: ${missing.join(" ")}`);
  if (new Set(got).size !== got.length) errors.push(`words twice: ${got.filter((x, i) => got.indexOf(x) !== i).join(" ")}`);
  if (got.some((x, i) => i && x < got[i - 1])) errors.push("wrong order");
  const secret = sc.silent ? got.filter((n) => startOf(n) > sc.silent[0] && startOf(n) + WORD < sc.silent[1]) : [];
  if (secret.length) errors.push(`words from the pause: ${secret.join(" ")}`);
  if (reader.pending) errors.push("last sentence never translated");
  clearInterval(watch);
  // The app may take up to 8 s to hand in the last audio before it lets go.
  let released = !(await state()).recording;
  const since = Date.now();
  while (!released && Date.now() - since < 15_000) { await sleep(250); released = !(await state()).recording; }
  if (!released) errors.push("still recording 15 s after Stop");
  if (memEnd - memStart > 150) errors.push(`memory grew from ${memStart} to ${memEnd} MB`);
  // What the app itself shows and saved in the archive.
  await sleep(1000);
  try {
    const saved = (() => {
      const dir = path.join(simctl("get_app_container", udid, BID, "data").trim(), "Documents/manuscripts");
      const files = fs.readdirSync(dir).filter((f) => f.startsWith(sid)); // session-khutbah.json
      if (files.length > 1) errors.push(`${files.length} archive entries for one khutbah`);
      return JSON.parse(fs.readFileSync(path.join(dir, files[0] ?? `${sid}.json`), "utf8"));
    })();
    if (saved.segments.map((s) => s.arabic).join("|") !== reader.segs.map((s) => s.arabic).join("|")) errors.push(`archive differs: ${saved.segments.length} sentences instead of ${reader.segs.length}`);
  } catch (e) { errors.push(`nothing in the archive (${e.code ?? e.message})`); }
  if (errors.length && lags.length) errors.push(`behind the speech, in seconds of audio (at:behind): ${lags.join(" ")}`);
  if (errors.length) { try { simctl("io", udid, "screenshot", `screenshots/failed-${name}.png`); } catch { /* optional */ } }
  console.log(`${errors.length ? "✗" : "✓"} ${name}: let go ${((Date.now() - t0) / 1000 - sc.stop / sc.speed).toFixed(1)} s after Stop, ${got.length} words, ${reader.segs.length} sentences, memory ${memStart} → ${memEnd} MB${errors.map((e) => `\n    ${e}`).join("")}`);
  reader.close();
  try { simctl("terminate", udid, BID); } catch { /* not running */ }
  return errors;
}

const [udid, ...only] = process.argv.slice(2);
if (udid === "selftest") {
  const file = speechFile(120, 48000), at16 = path.join(tmp, "a.wav");
  execFileSync("ffmpeg", ["-loglevel", "error", "-y", "-i", file, "-ar", "16000", at16]);
  const b = fs.readFileSync(at16), got = hear(b.subarray(b.indexOf("data") + 8));
  const ok = got.length > 180 && got.every((x, i) => x === i) && [0, 5, 624, 5999].every((n) => read(spell(n)) === n);
  console.log(ok ? `OK: ${got.length} words read back` : `FAILED ${got.join(" ")}`);
  process.exit(ok ? 0 : 1);
}
const stop = await startServer();
let failed = 0;
try {
  for (const name of only.length ? only : Object.keys(SCENARIOS)) {
    aiDown = false; cut(false);
    if ((await scenario(udid, name)).length) failed++;
  }
} finally { stop(); }
console.log(failed ? `FAILED: ${failed} scenarios` : "OK: the app passed every scenario");
process.exit(failed ? 1 : 0);
