// The phone writes the text itself: the real app in the iPhone simulator, with
// the real speech model, listens to the khutbah recording of the website, and
// for Turkish to a computer voice (clear, and in a dome with far too much echo).
// The real server code runs behind it, with a fake AI that counts what it gets.
//
//   node local-test.mjs <simulator UDID> <folder with the model> <16 kHz wav> <folder with the Turkish model>
//   ONLY=verses        only the verses in a Turkish khutbah
//   ONLY=cellar        only a khutbah without internet
//   RECITED=<16 kHz wav> EXPECT=94:1,94:2   a real recording too (never one in this repository)
//
// Prints numbers only, never what was said.
import http from "node:http";
import net from "node:net";
import fs from "node:fs";
import path from "node:path";
import { execFileSync, spawn } from "node:child_process";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";
import { dome } from "./dome.mjs";

const BID = "app.khutbalive.ios", WORKER = 8907, AI = 8908, FRONT = 8909;
const [udid, models, wav, turkish] = process.argv.slice(2);
const here = path.dirname(fileURLToPath(import.meta.url));
const tmp = fs.mkdtempSync(path.join(tmpdir(), "khutba-local-"));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const words = (t) => t.match(/[\u0621-\u064a]{2,}/g) ?? [];
const turkishWords = (t) => t.toLocaleLowerCase("tr").match(/\p{L}{2,}/gu) ?? [];

// MARK: Fake AI

let heardSound = 0;
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  if (q.url.endsWith("/audio/transcriptions")) { heardSound++; return s.end(JSON.stringify({ text: "هذا نص من الخادم." })); }
  const answer = (o) => s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(o) } }] }));
  const said = JSON.parse(Buffer.concat(parts)).messages;
  if (said[0].content.startsWith("You summarize")) return answer({ title: "Test", summary: "Test.", keyPoints: [] });
  const user = JSON.parse(said[1].content);
  if (Array.isArray(user)) return answer({ t: user.map((x) => `T ${x.en}`) });
  const pieces = user.pending.split(/[.؟!]/).map((x) => x.trim());
  let rest = pieces.pop();
  if (user.flush && rest) { pieces.push(rest); rest = ""; }
  answer({ segments: pieces.filter(Boolean).map((a) => ({ arabic: a, english: "A sentence.", isQuran: false })), remainder: rest });
}).listen(AI, "127.0.0.1");

// MARK: Between the app and the server: counts what the phone sends

const sent = { audio: 0, text: 0 };
let offline = false; const lines = new Set();
const cut = (on) => { offline = on; if (on) for (const x of lines) x.destroy(); };
net.createServer((app) => {
  if (offline) return app.destroy();
  const srv = net.connect(WORKER, "127.0.0.1");
  for (const x of [app, srv]) { lines.add(x); x.on("error", () => {}); x.on("close", () => { lines.delete(x); app.destroy(); srv.destroy(); }); }
  let seen = "";
  app.on("data", (d) => {
    seen += d.toString("latin1");
    const re = /POST \/v1\/session\/[^ /]+\/(audio|text) HTTP/g;
    let m, end = 0;
    while ((m = re.exec(seen))) { sent[m[1]]++; end = re.lastIndex; }
    seen = seen.slice(Math.max(end, seen.length - 300)); // a line may arrive in two parts
  });
  app.pipe(srv); srv.pipe(app);
}).listen(FRONT, "127.0.0.1");

async function startServer() {
  const vars = path.join(tmp, "vars");
  fs.writeFileSync(vars, `STT_API_KEY=x\nTRANSLATE_API_KEY=x\nSTT_BASE_URL=http://127.0.0.1:${AI}\nTRANSLATE_BASE_URL=http://127.0.0.1:${AI}\nDAILY_BUDGET_USD=100000\n`);
  const p = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(WORKER), "--inspector-port", "9349", "--ip", "127.0.0.1", "--env-file", vars, "--persist-to", tmp, "--log-level", "error"],
    { cwd: path.join(here, ".."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
  for (let i = 0; i < 90; i++) {
    try { if ((await fetch(`http://127.0.0.1:${WORKER}/health`)).ok) return () => { try { process.kill(-p.pid); } catch { /* gone */ } }; } catch { /* not yet */ }
    await sleep(1000);
  }
  throw new Error("server did not start");
}

const simctl = (...a) => execFileSync("xcrun", ["simctl", ...a], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });

/** Plays a recording once, stops after 60 s and waits for the last text. */
async function listen(name, args, sound = wav, stopAt = 60, more = 15) {
  heardSound = 0; sent.audio = 0; sent.text = 0;
  const warned = { unclear: false, stopped: false };
  const sid = `local-${name}-${Date.now()}`, segments = [];
  let pending = "";
  const ws = new WebSocket(`ws://127.0.0.1:${WORKER}/v1/session/${sid}/ws?device=reader-${sid}&lang=en&canHost=0`);
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.type === "segments" || m.type === "backlog") segments.push(...m.segments);
    if (m.type === "sound") { warned.unclear ||= !!m.unclear; warned.stopped ||= m.ok === false; }
    if (m.type === "pending" || m.type === "backlog") pending = m.arabic ?? m.pending ?? "";
  };
  const beat = setInterval(() => { try { ws.send('{"type":"heartbeat","level":0.1}'); } catch { /* closed */ } }, 5000);
  try { simctl("terminate", udid, BID); } catch { /* not running */ }
  simctl("launch", udid, BID, "-skipOnboarding", "-statsAsked", "YES", "-backendURL", `http://127.0.0.1:${FRONT}`, "-sessionID", sid,
    "-testAudio", sound, "-testSpeed", "1", "-testStopAt", String(stopAt), "-phoneWrites", "YES", ...args);
  await sleep(30_000);
  try { simctl("io", udid, "screenshot", `screenshots/40-local-${name}.png`); } catch { /* optional */ }
  // After listening up to 20 s until the last piece is written.
  const until = Date.now() + (stopAt + more) * 1000;
  while (Date.now() < until && !(segments.length && !pending && Date.now() > until - 25_000)) await sleep(500);
  clearInterval(beat); ws.close();
  try { simctl("terminate", udid, BID); } catch { /* not running */ }
  const arabic = segments.map((s) => s.arabic).join(" ");
  console.log(`${name}: ${sent.text} texts and ${sent.audio} sounds sent, AI heard ${heardSound}, ${segments.length} sentences, ${words(arabic).length} Arabic words, ${turkishWords(arabic).length} words${warned.unclear ? ", warned" : ""}${warned.stopped ? ", stopped" : ""}`);
  return { arabic, segments, ...sent, heardSound, ...warned };
}

const errors = [];
const check = (ok, what) => { if (!ok) errors.push(what); };

/** The test run keeps all the sound and says when each step happened. */
function checkTestRun() {
  const dir = path.join(simctl("get_app_container", udid, BID, "data").trim(), "Documents/testruns");
  const files = fs.existsSync(dir) ? fs.readdirSync(dir).sort() : [], sound = files.findLast((f) => f.endsWith(".m4a")), log = files.findLast((f) => f.endsWith(".txt"));
  if (!sound || !log) return check(false, `no files of the test run: ${files}`);
  const seconds = Number(/estimated duration: ([\d.]+)/.exec(execFileSync("afinfo", [path.join(dir, sound)], { encoding: "utf8" }))?.[1] ?? 0);
  const steps = fs.readFileSync(path.join(dir, log), "utf8").trim().split("\n").map((l) => l.split("\t"));
  const count = {}; for (const [, step] of steps) count[step] = (count[step] ?? 0) + 1;
  console.log(`test run: ${seconds} s of sound, steps ${JSON.stringify(count)}`);
  check(seconds > 55 && seconds < 75, `test run: ${seconds} s of sound instead of 60`);
  // A slow simulator gives up after two slow tries, as a slow iPhone does.
  const work = steps.filter(([, step]) => step === "earlyWork").map(([, , d]) => JSON.parse(d));
  const slow = work.filter((w) => w.took > Math.max(3, w.sec * 0.4)).length;
  console.log(`early words: ${work.map((w) => `${w.sec.toFixed(1)} s in ${w.took.toFixed(1)} s`).join(", ")}`);
  check(work.length >= 2 || slow, "test run: no early words though the phone is quick enough");
  for (const step of ["start", "level", "cut", "written", "sent", "shown"]) check(count[step], `test run: no "${step}" in the log`);
  check(steps.every(([t, , d]) => t >= 0 && d !== "{}" && JSON.parse(d)), "test run: a line of the log is broken");
}
function silence(out, seconds) { const h = Buffer.alloc(44 + seconds * 32000); h.write("RIFF", 0); h.write("WAVEfmt ", 8); h.writeUInt32LE(16, 16); h.write("data", 36); h.writeUInt32LE(seconds * 32000, 40); fs.writeFileSync(out, h); }
/** 16 bit samples of wav files one after another, with half a second between. */
function join(out, files) {
  const data = files.flatMap((f) => { const b = fs.readFileSync(f); let at = 12; while (b.toString("latin1", at, at + 4) !== "data") at += 8 + b.readUInt32LE(at + 4); return [b.subarray(at + 8, at + 8 + b.readUInt32LE(at + 4)), Buffer.alloc(16000)]; });
  const pcm = Buffer.concat(data), h = Buffer.alloc(44);
  h.write("RIFF", 0); h.writeUInt32LE(36 + pcm.length, 4); h.write("WAVEfmt ", 8); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22); h.writeUInt32LE(16000, 24); h.writeUInt32LE(32000, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write("data", 36); h.writeUInt32LE(pcm.length, 40);
  fs.writeFileSync(out, Buffer.concat([h, pcm])); return pcm.length / 32000;
}
const verseList = (r) => r.segments.flatMap((s) => { const m = /^(\d+):(\d+)(?:-(\d+))?$/.exec(s.verse ?? ""); return m ? Array.from({ length: (m[3] ?? m[2]) - m[2] + 1 }, (_, i) => `${m[1]}:${+m[2] + i}`) : []; });

/** Both recognisers together: a verse in the middle of a Turkish khutbah. */
async function recited() {
  const say = (voice, name, text) => { const f = path.join(tmp, name); execFileSync("say", ["-v", voice, "-o", f, "--file-format=WAVE", "--data-format=LEI16@16000", text]); return f; };
  const before = say("Yelda", "v1.wav", "Aziz müminler. Yüce dinimiz İslam, insanlar arasında kardeşliği ve yardımlaşmayı emreder. Yüce Rabbimiz Kur'an-ı Kerim'de şöyle buyuruyor.");
  const verse = say("Majed", "v2.wav", "إِنَّ اللَّهَ يَأْمُرُ بِالْعَدْلِ وَالْإِحْسَانِ وَإِيتَاءِ ذِي الْقُرْبَىٰ وَيَنْهَىٰ عَنِ الْفَحْشَاءِ وَالْمُنكَرِ وَالْبَغْيِ يَعِظُكُمْ لَعَلَّكُمْ تَذَكَّرُونَ");
  const after = say("Yelda", "v3.wav", "Değerli kardeşlerim. Anne ve babamıza iyi davranalım, onların duasını alalım. Hastalarımızı ziyaret edelim, yetimlerin başını okşayalım.");
  // The simulator is slow: time to write everything before the end.
  const quiet = path.join(tmp, "quiet.wav"); silence(quiet, 50);
  const mixed = path.join(tmp, "verses.wav"), both = ["-sourceLang", "tr", "-localModelDir", models, "-localModelDirTr", turkish, "-testRun", "YES", "-secondEarSlow", "YES"];
  const v = await listen("turkish-verses", both, mixed, Math.ceil(join(mixed, [before, verse, after, quiet])), 30);
  const at = v.segments.findIndex((s) => s.verse === "16:90"), found = verseList(v);
  console.log(`verses: ${found.join(" ") || "none"}, ${JSON.stringify(earSteps())}`);
  check(at > 0 && turkishWords(v.segments.slice(0, at).map((s) => s.arabic).join(" ")).includes("kardeşliği"), "the verse is missing or not after what was said before it");
  check(at >= 0 && turkishWords(v.segments.slice(at + 1).map((s) => s.arabic).join(" ")).includes("ziyaret"), "the Turkish after the verse is missing");
  check(found.every((x) => x === "16:90"), "a verse nobody recited");
  check(v.audio === 0 && v.heardSound === 0, "verses: sound left the phone");
  if (!process.env.RECITED) return;
  const whole = path.join(tmp, "recording.wav"), r = await listen("recording", both, whole, Math.ceil(join(whole, [process.env.RECITED, quiet])), 30), got = verseList(r), want = (process.env.EXPECT ?? "").split(",").filter(Boolean);
  console.log(`recording: ${got.join(" ") || "none"}, ${JSON.stringify(earSteps())}`);
  check(want.every((x) => got.includes(x)) && got.every((x) => want.includes(x)), `recording: expected ${want.join(" ")}`);
}
/** What the Arabic recogniser did, from the log of the test run (no words). */
function earSteps() {
  const dir = path.join(simctl("get_app_container", udid, BID, "data").trim(), "Documents/testruns"), log = fs.readdirSync(dir).filter((f) => f.endsWith(".txt")).sort().at(-1);
  return fs.readFileSync(path.join(dir, log), "utf8").trim().split("\n").map((l) => l.split("\t")).filter(([, step]) => step === "arabic").map(([, , d]) => { const { text, ...o } = JSON.parse(d); return o; });
}

/** In a basement: the internet goes away (or was never there), Stop is tapped
 *  without it, iOS closes the app, and later it is opened with internet. */
async function cellar(name, cutAt) {
  const said = ["Aziz müminler. Yüce dinimiz İslam, insanlar arasında kardeşliği ve yardımlaşmayı emreder.", "Komşusu açken tok yatan bizden değildir buyuran Peygamberimiz, bizlere paylaşmayı öğretmiştir.",
    "Anne ve babamıza iyi davranalım, onların duasını alalım.", "Çocuklarımıza güzel ahlakı öğretelim, onlara örnek olalım.", "Hastalarımızı ziyaret edelim, yetimlerin başını okşayalım.", "Sözlerimizi güzel bir dua ile bitirelim. Allah hepimizi affetsin ve bizleri doğru yoldan ayırmasın."];
  const files = said.map((t, i) => { const f = path.join(tmp, `c${i}.wav`); execFileSync("say", ["-v", "Yelda", "-o", f, "--file-format=WAVE", "--data-format=LEI16@16000", t]); return f; });
  const quiet = path.join(tmp, "c-quiet.wav"), sound = path.join(tmp, "cellar.wav"); silence(quiet, 15);
  const seconds = Math.ceil(join(sound, [...files, quiet])), sid = `local-${name}-${Date.now()}`;
  const app = (...args) => { try { simctl("terminate", udid, BID); } catch { /* not running */ } simctl("launch", udid, BID, "-skipOnboarding", "-statsAsked", "YES", "-agreedLevel", "1", "-sourceLang", "tr", "-localModelDirTr", turkish, "-backendURL", `http://127.0.0.1:${FRONT}`, ...args); };
  const dir = path.join(simctl("get_app_container", udid, BID, "data").trim(), "Documents/manuscripts"), before = new Set(fs.existsSync(dir) ? fs.readdirSync(dir) : []);
  const archive = () => (fs.existsSync(dir) ? fs.readdirSync(dir) : []).filter((f) => !before.has(f)).map((f) => JSON.parse(fs.readFileSync(path.join(dir, f), "utf8")));
  sent.audio = 0; cut(cutAt === 0);
  app("-sessionID", sid, "-testAudio", sound, "-testSpeed", "1", "-testStopAt", String(seconds), "-phoneWrites", "YES");
  if (cutAt) { await sleep((cutAt + 4) * 1000); cut(true); }
  await sleep((seconds - cutAt) * 1000);
  try { simctl("io", udid, "screenshot", `screenshots/41-${name}-offline.png`); } catch { /* optional */ }
  await sleep(30_000);
  const kept = archive();
  check(kept.length === 1 && kept[0].waiting?.length > 0, `${name}: nothing waits in the archive after Stop (${kept.length} entries, ${kept[0]?.waiting?.length ?? 0} pieces)`);
  try { simctl("terminate", udid, BID); simctl("io", udid, "screenshot", `screenshots/42-${name}-saved.png`); } catch { /* optional */ }
  cut(false);
  app("-sessionID", `${sid}-later`);
  let end = []; for (let i = 0; i < 90; i++) { end = archive(); if (end.length === 1 && !end[0].waiting?.length) break; await sleep(1000); }
  const m = end[0], heard = turkishWords((m?.segments ?? []).map((s) => s.arabic).join(" "));
  // The hearing model may split or misspell one word ("komşu su"), so every sentence has several.
  const marks = [["kardeşliği", "yardımlaşmayı", "emreder"], ["komşusu", "açken", "yatan", "değildir"], ["babamıza", "davranalım", "duasını"], ["çocuklarımıza", "ahlakı", "öğretelim"], ["hastalarımızı", "ziyaret", "yetimlerin"], ["sözlerimizi", "bitirelim", "affetsin"]];
  const at = marks.map((ws) => Math.min(...ws.map((w) => heard.indexOf(w)).filter((i) => i >= 0), Infinity)).map((i) => i === Infinity ? -1 : i);
  console.log(`${name}: ${kept[0]?.segments.length ?? 0} sentences and ${kept[0]?.waiting?.length ?? 0} waiting pieces after Stop, ${m?.segments.length ?? 0} sentences at the end, words at ${at.join(" ")}`);
  check(end.length === 1 && !m.waiting?.length, `${name}: not translated afterwards`);
  check(at.every((x) => x >= 0) && at.every((x, i) => !i || x > at[i - 1]), `${name}: sentences missing or in the wrong order`);
  check(marks.every((ws) => ws.filter((w) => heard.filter((x) => x === w).length > 1).length < 2), `${name}: a sentence twice`);
  // These sentences are made up here, so they may be printed.
  if (errors.some((e) => e.startsWith(`${name}:`))) console.log(`${name} heard: ${heard.join(" ")}`);
  check((m?.segments ?? []).every((s) => s.english && s.english !== "…"), `${name}: a sentence without a translation`);
  check(sent.audio === 0, `${name}: sound left the phone`);
  try { simctl("terminate", udid, BID); } catch { /* not running */ }
}

const stop = await startServer();
try {
  if (process.env.ONLY !== "verses") { await cellar("cellar", 14); await cellar("cellar-from-the-start", 0); }
  if (process.env.ONLY !== "cellar") await recited();
  if (!process.env.ONLY) {
  const a = await listen("phone", ["-localModelDir", models, "-testRun", "YES"]);
  checkTestRun();
  check(a.text >= 2, "the phone sent no texts");
  check(a.audio === 0, "sound left the phone although it must not");
  check(a.heardSound === 0, "the AI got sound");
  check(a.segments.length >= 1, "no sentence appeared");
  check(words(a.arabic).length >= 15, "hardly any Arabic words in 35 s of a khutbah");

  // The recogniser cannot start: no text, and still no sound leaves the phone.
  const broken = path.join(tmp, "broken"); fs.mkdirSync(broken);
  for (const f of fs.readdirSync(models).filter((f) => f.endsWith(".gguf"))) fs.writeFileSync(path.join(broken, f), "not a model");
  const b = await listen("broken", ["-localModelDir", broken]);
  check(b.audio === 0 && b.heardSound === 0, "sound left the phone after an error");
  check(b.segments.length === 0, "a sentence nobody wrote");

  // Turkish, written by its own small model.
  const said = `Aziz müminler. Yüce dinimiz İslam, insanlar arasında kardeşliği ve yardımlaşmayı emreder. Komşusu açken tok yatan bizden değildir buyuran Peygamberimiz, bizlere paylaşmayı öğretmiştir. Değerli kardeşlerim. Namaz müminin miracıdır, onu vaktinde ve huşu içinde kılmaya özen gösterelim. Anne ve babamıza iyi davranalım, onların duasını alalım. Çocuklarımıza güzel ahlakı öğretelim, onlara örnek olalım. Yalandan, gıybetten ve israftan uzak duralım. Hastalarımızı ziyaret edelim, yetimlerin başını okşayalım. Bugün cuma günüdür. Bu mübarek günde birbirimize dua edelim ve küs olanları barıştıralım. Sözlerimizi güzel bir dua ile bitirelim. Allah hepimizi affetsin ve bizleri doğru yoldan ayırmasın.`;
  const clear = path.join(tmp, "tr.wav"), echo = path.join(tmp, "tr-dome.wav"), long = path.join(tmp, "tr-long.wav");
  execFileSync("say", ["-v", "Yelda", "-o", clear, "--file-format=WAVE", "--data-format=LEI16@16000", said]);
  execFileSync("say", ["-v", "Yelda", "-o", long, "--file-format=WAVE", "--data-format=LEI16@16000", `${said} ${said} ${said}`]);
  fs.writeFileSync(echo, dome(fs.readFileSync(long)));
  const t = await listen("turkish", ["-sourceLang", "tr", "-localModelDirTr", turkish], clear);
  const heard = new Set(turkishWords(t.arabic)), meant = [...new Set(turkishWords(said))], right = meant.filter((w) => heard.has(w)).length / meant.length;
  console.log(`turkish: ${Math.round(right * 100)} % of the different words are there`);
  check(t.text >= 2 && t.segments.length >= 1, "Turkish: no text came");
  check(t.audio === 0 && t.heardSound === 0, "Turkish: sound left the phone");
  check(right > 0.7, "Turkish: too many words are wrong or missing");
  check(!t.unclear && !t.stopped, "Turkish: a warning although the sound is clear");
  const d = await listen("turkish-dome", ["-sourceLang", "tr", "-localModelDirTr", turkish], echo, 130);
  check(d.unclear || d.stopped, "Turkish: no warning in a dome with far too much echo");
  check(d.audio === 0 && d.heardSound === 0, "Turkish: sound left the phone in the dome");
  }
} finally { stop(); }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: the phone writes the text itself");
process.exit(errors.length ? 1 : 0);
