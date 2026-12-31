// The phone writes the text itself: the real app in the iPhone simulator, with
// the real speech model, listens to the khutbah recording of the website, and
// for Turkish to a computer voice (clear, and in a dome with far too much echo).
// The real server code runs behind it, with a fake AI that counts what it gets.
//
//   node local-test.mjs <simulator UDID> <folder with the model> <16 kHz wav> <folder with the Turkish model>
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
  const user = JSON.parse(JSON.parse(Buffer.concat(parts)).messages[1].content);
  if (Array.isArray(user)) return answer({ t: user.map((x) => `T ${x.en}`) });
  const pieces = user.pending.split(/[.؟!]/).map((x) => x.trim());
  let rest = pieces.pop();
  if (user.flush && rest) { pieces.push(rest); rest = ""; }
  answer({ segments: pieces.filter(Boolean).map((a) => ({ arabic: a, english: "A sentence.", isQuran: false })), remainder: rest });
}).listen(AI, "127.0.0.1");

// MARK: Between the app and the server: counts what the phone sends

const sent = { audio: 0, text: 0 };
net.createServer((app) => {
  const srv = net.connect(WORKER, "127.0.0.1");
  for (const x of [app, srv]) { x.on("error", () => {}); x.on("close", () => { app.destroy(); srv.destroy(); }); }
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
async function listen(name, args, sound = wav, stopAt = 60) {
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
  const until = Date.now() + (stopAt + 15) * 1000;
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
const stop = await startServer();
try {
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
} finally { stop(); }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: the phone writes the text itself");
process.exit(errors.length ? 1 : 0);
