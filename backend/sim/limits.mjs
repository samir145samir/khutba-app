// The rules that protect the owner's money, against the real server code:
// only Fridays (or a day the owner opened), 90 minutes, no sound, and the last
// fifth of the day's money only for khutbahs that already run.
//   node sim/limits.mjs
import http from "node:http";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { localDay } from "../src/days.ts";

const PORT = 8877, AI = 8878, BASE = `http://127.0.0.1:${PORT}`, KEY = "test-key", sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
let tokens = 0, calls = 0;
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  const user = JSON.parse(JSON.parse(Buffer.concat(parts)).messages[1].content); calls++;
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ segments: [{ arabic: user.pending, english: "A.", isQuran: false }], remainder: "" }) } }], usage: { prompt_tokens: 0, completion_tokens: tokens } }));
}).listen(AI, "127.0.0.1");

async function server(vars) {
  const dir = mkdtempSync(join(tmpdir(), "khutba-limits-")), file = join(dir, "vars");
  writeFileSync(file, Object.entries({ OPEN_ALWAYS: "", SOUND_ON: "", ADMIN_KEY: KEY, STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, PRICE_OUT: "1", ...vars }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
  const p = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9337", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
    { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
  for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }
  return async () => { try { process.kill(-p.pid); } catch { /* gone */ } await sleep(1500); };
}
const post = async (path, body, headers = {}) => { const r = await fetch(BASE + path, { method: "POST", headers, body: JSON.stringify(body) }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; };
let place = 0;
async function phone() {
  const id = `p${++place}`, at = await post("/v1/locate", { lat: 10 + place, lon: 10, create: true, stats: false }, { "x-device-id": id });
  if (!at.session) return { at };
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${at.session}/ws?device=${id}&canHost=1&lang=en`), notices = [];
  ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "notice") notices.push(m.code); };
  await new Promise((ok) => (ws.onopen = ok)); await sleep(200);
  return { at, notices, close: () => ws.close(), say: (text = "اتقوا الله عباد الله") => post(`/v1/session/${at.session}/text`, { text, sec: 10, poor: false }, { "x-device-id": id }),
           sound: () => post(`/v1/session/${at.session}/audio`, {}, { "x-device-id": id }) };
}
const zones = ["Pacific/Kiritimati", "Pacific/Niue", "Europe/Berlin", "America/New_York", "Asia/Tokyo"], now = Date.now();
const shut = zones.find((z) => !localDay(now, z).friday), today = localDay(now, shut).date;

let stop = await server({ TEST_ZONE: shut });
try {
  const a = await phone();
  check(a.at.session === null && a.at.open === false, `not Friday, but a khutbah opens: ${JSON.stringify(a.at)}`);
  check((await post("/v1/locate", { cell: [10, 10] })).open === false, "readers do not learn that it is no Friday");
  // Around the app: a session with an invented name.
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/invented/ws?device=x&canHost=1`); await new Promise((ok) => (ws.onopen = ok)); await sleep(200);
  const r = await post("/v1/session/invented/text", { text: "اتقوا الله عباد الله", sec: 10, poor: false }, { "x-device-id": "x", "x-cf-zone": "Europe/Berlin" });
  check(r.status === 503 && r.code === "closed" && calls === 0, `not Friday, but text is translated: ${JSON.stringify(r)}, ${calls} calls`); ws.close();
  check((await post("/v1/admin/open", { day: today, on: true })).status === 401, "a stranger can open a day");
  check((await post("/v1/admin/open", { day: "tomorrow", on: true }, { "x-admin-key": KEY })).status === 400, "a wrong day is taken");
  check((await post("/v1/admin/open", { day: today, on: true }, { "x-admin-key": KEY })).openDays?.[0] === today, "the owner cannot open a day");
  const b = await phone();
  check(b.at.open === true && (await b.say()).status === 200, "the opened day is not open"); b.close();
  await post("/v1/admin/open", { day: today, on: false }, { "x-admin-key": KEY });
  check((await phone()).at.open === false, "the closed day is still open");
} finally { await stop(); }

stop = await server({ OPEN_ALWAYS: "1", MAX_KHUTBAH_MS: "4000", NEW_KHUTBAH_MS: "6000", DAILY_BUDGET_USD: "1", SESSION_BUDGET_USD: "100" });
try {
  const a = await phone();
  check((await a.say()).status === 200, "a khutbah does not begin");
  check((await a.sound()).status === 410, "sound is accepted");
  await sleep(4_500); const late = await a.say();
  check(late.status === 503 && late.code === "time" && a.notices.includes("time"), `no end after the longest time: ${JSON.stringify(late)}`);
  await sleep(18_000); check((await a.say()).status === 200, "no second khutbah after a long silence");
  // 85 % of the day's money is gone: who runs goes on, nobody new begins.
  const c = await phone(); tokens = 850_000; check((await c.say()).status === 200, "a second mosque is stopped"); tokens = 10;
  const d = await phone(), n = await d.say();
  check(n.status === 503 && n.code === "limit", `a new khutbah begins with the last money: ${JSON.stringify(n)}`);
  check((await c.say()).status === 200, "a running khutbah breaks off");
  tokens = 200_000; await c.say(); tokens = 10;
  check((await c.say()).code === "limit", "more than the day's money is spent");
  a.close(); c.close(); d.close();
} finally { await stop(); }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: Fridays, 90 minutes, no sound, money");
process.exit(errors.length ? 1 : 0);
