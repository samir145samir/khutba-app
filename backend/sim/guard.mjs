// What the owner can do when something goes wrong, against the real server
// code: stop everything, take one khutbah down, see and close reports.
//   node sim/guard.mjs
import http from "node:http";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8879, AI = 8880, BASE = `http://127.0.0.1:${PORT}`, OWNER = { "x-admin-key": "test-key" }, sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
let calls = 0, slow = 0, broken = false;
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  if (q.method === "GET") return s.end("{}");
  if (broken) { s.statusCode = 429; return s.end(JSON.stringify({ error: { message: "Secret sentence.", code: "insufficient_quota" } })); }
  const asked = JSON.parse(Buffer.concat(parts)); if (!asked.messages[1]) return s.end("{}"); // only: is there credit?
  const user = JSON.parse(asked.messages[1].content); calls++;
  if (slow) await sleep(slow);
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ segments: [{ arabic: user.pending, english: "Secret sentence.", isQuran: false }], remainder: "" }) } }], usage: { prompt_tokens: 1, completion_tokens: 1 } }));
}).listen(AI, "127.0.0.1");

const dir = mkdtempSync(join(tmpdir(), "khutba-guard-")), file = join(dir, "vars");
writeFileSync(file, Object.entries({ OPEN_ALWAYS: "1", ADMIN_KEY: "test-key", APP_STORE_URL: "https://testflight.apple.com/join/x", CARE_KEY: "care-key", STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, TRANSLATE_MODEL: "m", IP_REPORTS_PER_HOUR: "6", READER_GONE_MS: "3000" }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
const server = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9338", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
  { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }

const post = async (path, body, headers = {}) => { const r = await fetch(BASE + path, { method: "POST", headers, body: JSON.stringify(body) }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; };
const code = async (c) => (await (await fetch(`${BASE}/v1/code?c=${c}`)).json()).session;
const locate = (id, lat) => post("/v1/locate", { lat, lon: 10, create: true, place: "Testmoschee", mosque: true, stats: false }, { "x-device-id": id });
async function join_(session, id, canHost) {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${session}/ws?device=${id}&canHost=${canHost ? 1 : 0}&lang=en&src=ar`), got = [];
  ws.onmessage = (e) => got.push(JSON.parse(e.data));
  await new Promise((ok) => (ws.onopen = ok)); await sleep(300);
  return { got, ws, has: (type) => got.some((m) => m.type === type), last: (type) => got.filter((m) => m.type === type).at(-1),
           say: (text = "اتقوا الله عباد الله") => post(`/v1/session/${session}/text`, { text, sec: 10, poor: false }, { "x-device-id": id }) };
}
try {
  for (const [path, body] of [["stop", { on: true }], ["remove", { session: "abcdef" }], ["report-done", { id: "rep:1" }], ["release", { build: 40 }], ["update", { build: 40, hint: "must" }]]) check((await post(`/v1/admin/${path}`, body)).status === 401, `a stranger can use ${path}`);

  // Updates: the owner decides for each version, and a new one starts as a must.
  const appHint = async (build) => (await fetch(`${BASE}/v1/app?build=${build}`)).json(), owner = (path, body) => post(`/v1/admin/${path}`, body, OWNER);
  check((await appHint(30)).hint === "none", "a hint without any version");
  for (const build of [9, 10, 11]) check((await owner("release", { build })).ok, "a version is not taken");
  check((await appHint(8)).hint === "must" && (await appHint(11)).hint === "none", "a new version is no must by itself");
  for (const build of [9, 10, 11]) await owner("update", { build, hint: "none" });
  check((await owner("release", { build: 9 })).ok && (await appHint(8)).hint === "none", "the owner cannot take a must back");
  check((await owner("update", { build: 12, hint: "must" })).status === 404 && (await owner("update", { build: 11, hint: "now" })).status === 400, "a wrong choice is taken");
  const chosen = await owner("update", { build: 10, hint: "must" });
  check(chosen.releases?.map((r) => `${r.build}${r.hint}`).join() === "11none,10must,9none", `versions: ${JSON.stringify(chosen.releases)}`);
  check((await owner("release", { build: 10 })).ok && (await appHint(9)).hint === "must", "a known version loses the choice");
  await owner("update", { build: 11, hint: "banner" });
  const [a9, a10, a11] = [await appHint(9), await appHint(10), await appHint(11)];
  check(a9.hint === "must" && a10.hint === "banner" && a10.build === 11 && a11.hint === "none" && a9.url.startsWith("https://"), `hints: ${JSON.stringify([a9, a10, a11])}`);
  check((await fetch(`${BASE}/v1/app?build=x`)).status === 400, "a wrong build number is taken");

  // A khutbah with a reader.
  const { session } = await locate("imam", 50), imam = await join_(session, "imam", true), reader = await join_(session, "reader", false);
  check((await imam.say()).status === 200 && reader.last("segments")?.segments[0].english === "Secret sentence.", "the khutbah does not run");

  // Codes: the whole one or nothing.
  const short = session.replace(/-/g, "").slice(0, 6);
  check(await code(short) === session, "the code of a khutbah does not work");
  for (const c of ["", short.slice(0, 1), short.slice(0, 5), short + session.replace(/-/g, "")[6]]) check(await code(c) === null, `the code "${c}" finds a khutbah`);

  // Reports.
  check((await post("/v1/report", { session, reason: "nonsense" })).status === 400, "a report without a real reason is taken");
  check((await post("/v1/report", { session, reason: "wrong", note: "<b>x</b> " + "a".repeat(900), lang: "en", text: ["invented"] })).ok === true, "a report is refused");
  check((await post("/v1/report", { session: "0000000000", reason: "other", text: ["from the phone", 5] })).ok === true, "a report from the archive is refused");
  const admin = async () => (await (await fetch(`${BASE}/v1/admin`, { headers: OWNER })).json()).guard;
  let g = await admin();
  check(g.reports.length === 2 && g.running.length === 1 && g.running[0].mosque === "Testmoschee" && !g.stopped, `dashboard: ${JSON.stringify(g)}`);
  const [archive, live] = g.reports;
  check(live.from === "server" && live.text[0] === "Secret sentence." && live.note.length === 500 && live.running && live.mosque === "Testmoschee", `report: ${JSON.stringify(live)}`);
  check(archive.from === "phone" && archive.text.length === 1 && !archive.running, `report from the archive: ${JSON.stringify(archive)}`);
  check(!/imam|reader|127\.0/.test(JSON.stringify(g.reports)), "a report says who sent it");
  check((await post("/v1/admin/report-done", { id: archive.id }, OWNER)).reports.length === 1, "a report cannot be closed");
  // Whoever looks after the app: reads, and nothing else.
  const care = (key) => fetch(`${BASE}/v1/care`, { headers: { "x-care-key": key } });
  check((await care("wrong")).status === 401 && (await care("test-key")).status === 401, "a stranger can read the care page");
  const cared = await (await care("care-key")).json();
  check(cared.reports?.length === 1 && cared.liveNow === 1 && !JSON.stringify(cared).includes(session), `care: ${JSON.stringify(cared).slice(0, 400)}`);
  // The error log names the reason, never what was said.
  broken = true;
  check((await post("/v1/summarize", { lang: "en", segments: Array(4).fill({ arabic: "ا", english: "Secret sentence." }) }, { "x-device-id": "old" })).status === 502, "a failed summary is no error");
  // No credit at OpenAI: the check of every 15 minutes notices, and when it is over.
  const checkNow = async () => { await fetch(`${BASE}/cdn-cgi/handler/scheduled`); return (await (await care("care-key")).json()); };
  const none = await checkNow(); check(none.openai === "credit" && !none.openaiAnswered, "an empty credit is not noticed");
  broken = false;
  const again_ = await checkNow(); check(again_.openai === "ok" && Date.now() - Date.parse(again_.openaiAnswered) < 60_000, "the credit is back, but not noticed");
  const { faults } = await (await care("care-key")).json();
  check(faults.length === 1 && faults[0].what === "summary" && faults[0].why === "429 insufficient_quota" && !JSON.stringify(faults).includes("Secret"), `error log: ${JSON.stringify(faults)}`);
  // The old test bench is gone.
  check((await post("/v1/lab/translate", { engine: "openai", ar: "x" }, { "x-lab-key": "x" })).status === 404, "the test bench answers");

  for (const h of [{ "x-admin-key": "care-key" }, { "x-care-key": "care-key" }]) check((await post("/v1/admin/stop", { on: true }, h)).status === 401, "the care key can stop everything");
  check((await post("/telegram", { message: { text: "/guthaben 20", chat: { id: 1407461590, type: "private" } } })).status === 401, "a stranger can speak as Telegram");
  let refused = 0; for (let i = 0; i < 8; i++) if ((await post("/v1/report", { session, reason: "other" }, { "x-device-id": `r${i}` })).status === 429) refused++;
  check(refused > 0, "one connection can send any number of reports");

  // Stop: at once for who is there, and nobody new.
  const before = calls;
  check((await post("/v1/admin/stop", { on: true }, OWNER)).stopped === true, "stop does not stop"); await sleep(300);
  check(imam.last("notice")?.code === "closed" && imam.last("notice")?.stopped === true, "the recording phone is not told");
  const no = await imam.say(); check(no.status === 503 && no.code === "closed", `text is taken while stopped: ${JSON.stringify(no)}`);
  const other = await locate("other", 51); check(other.session === null && other.open === false && other.stopped === true, `a khutbah opens while stopped: ${JSON.stringify(other)}`);
  const late = await join_(session, "late", false); late.ws.send(JSON.stringify({ type: "lang", value: "fr" })); await sleep(500);
  const sum = await post("/v1/summarize", { segments: Array(4).fill({ arabic: "a", english: "b" }), lang: "en" }); check(sum.status === 503, "summaries go on while stopped");
  check(calls === before, `${calls - before} paid requests while stopped`);
  check((await post("/v1/admin/stop", { on: false }, OWNER)).stopped === false && (await imam.say()).status === 200, "it does not go on after the stop");

  // Taken down in the middle of a sentence.
  slow = 1500; const said = imam.say("أيها الناس اتقوا ربكم"); await sleep(400);
  g = await post("/v1/admin/remove", { session }, OWNER); check(g.running?.length === 0, "a removed khutbah is still listed");
  const seen = reader.got.length; await said; slow = 0; await sleep(400);
  check(reader.has("removed") && reader.last("backlog").segments.length === 0, "the readers keep the text");
  check(!reader.got.slice(seen).some((m) => m.type === "segments"), "text goes out after the removal");
  check(await code(short) === null, "the code of a removed khutbah works");
  const again = await join_(session, "nosy", true); check(again.has("removed") && !JSON.stringify(again.got).includes("Secret") && again.last("role") === undefined, `a removed khutbah can be opened: ${JSON.stringify(again.got)}`);
  again.ws.send('{"type":"canHost","value":true}'); await sleep(200);
  const back = await again.say(); check(back.status === 503 && back.code === "closed", `a removed khutbah goes on: ${JSON.stringify(back)}`);
  check((await post(`/v1/session/${session}/summary?lang=en`, {})).status === 404, "a removed khutbah has a summary");
  check((await locate("imam", 50)).session === null, "the blocked phone opens a new khutbah");
  // The mosque itself goes on, the blocked phone cannot join in as recorder.
  const next = await locate("muezzin", 50); check(!!next.session && next.session !== session, "the mosque cannot start again");
  const bad = await join_(next.session, "imam", true), kick = await bad.say(); check(kick.status === 503, "the blocked phone writes into another khutbah");
  const good = await join_(next.session, "muezzin", true); await sleep(200);
  check((await good.say()).status === 200, "the khutbah does not go on with another phone");

  // "3 people reading": not the phone that records, no TV, nobody who is gone.
  const hall = (await locate("recorder", 53)).session, sign = '{"type":"heartbeat","level":0}', ping = '{"type":"ping"}';
  const rec = await join_(hall, "recorder", true), app = await join_(hall, "app", false), web = await join_(hall, "web", false), tv = await join_(hall, "tv&ch=tv", false);
  const alive = setInterval(() => { for (const p of [rec, app]) p.ws.send(sign); for (const p of [web, tv]) p.ws.send(ping); }, 400);
  const count = async (n, what) => { const all = [rec, app, web, tv].map((p) => p.last("stats")?.listeners), dir = (await admin()).running.find((e) => e.session === hall)?.listeners;
    check(all.every((x) => x === n) && dir === n, `${what}: ${all} (dashboard ${dir}) instead of ${n}`); };
  await count(2, "recorder, app, page and TV");
  const lost = await join_(hall, "lost", false); await count(3, "one more");
  await sleep(4500); check(rec.last("stats").listeners === 2, `gone without a word, but counted: ${rec.last("stats").listeners}`); lost.ws.close(); await sleep(300);
  await count(2, "after it is really gone");
  web.ws.send('{"type":"away","value":true}'); await sleep(1500); check(rec.last("stats").listeners === 1, "a page nobody looks at is counted");
  web.ws.send('{"type":"away","value":false}'); await sleep(1500); check(rec.last("stats").listeners === 2, "a page somebody looks at again is not counted");
  const twice = await join_(hall, "app", false); check(rec.last("stats").listeners === 2, "a phone that reconnects is counted twice"); app.ws = twice.ws; app.got = twice.got; app.last = twice.last;
  rec.ws.send('{"type":"canHost","value":false}'); await sleep(300); await count(2, "after the end the recorder counts as a reader");
  // Start and stop right after each other (a bad line delivers both at once):
  // the stop counts, or the last sentence waits and nobody else can record.
  for (let i = 0; i < 5; i++) { rec.ws.send('{"type":"canHost","value":true}'); rec.ws.send('{"type":"canHost","value":false}'); await sleep(300); }
  check(rec.got.filter((m) => m.type === "role").at(-1)?.role === "reader", "start and stop at once: the phone still counts as recording");
  clearInterval(alive);
  for (const p of ["/sources", "/quellen"]) check((await (await fetch(BASE + p)).text()).includes("The ggml authors"), `${p} is missing`);
} catch (e) { errors.push(String(e.stack ?? e)); }
try { process.kill(-server.pid); } catch { /* gone */ }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: stop, take down, reports, updates");
process.exit(errors.length ? 1 : 0);
