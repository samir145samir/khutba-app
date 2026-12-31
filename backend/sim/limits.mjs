// The rules that protect the owner's money, against the real server code:
// every day or only Fridays (and days the owner opened), 90 minutes, no Arabic sound, a
// limit for all sound, and the last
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
  if (q.url.endsWith("/audio/transcriptions")) return s.end(JSON.stringify({ text: "Ey müminler Allah'tan korkun" }));
  const user = JSON.parse(JSON.parse(Buffer.concat(parts)).messages[1].content); calls++;
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ segments: [{ arabic: user.pending, english: "A.", isQuran: false }], remainder: "" }) } }], usage: { prompt_tokens: 0, completion_tokens: tokens } }));
}).listen(AI, "127.0.0.1");

async function server(vars) {
  const dir = mkdtempSync(join(tmpdir(), "khutba-limits-")), file = join(dir, "vars");
  writeFileSync(file, Object.entries({ OPEN_ALWAYS: "", SOUND_ON: "1", SOUND_BUDGET_USD: "3", STT_BASE_URL: `http://127.0.0.1:${AI}`, ADMIN_KEY: KEY, STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, PRICE_OUT: "1", ...vars }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
  const p = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9337", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
    { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
  for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }
  return async () => { try { process.kill(-p.pid); } catch { /* gone */ } await sleep(1500); };
}
const post = async (path, body, headers = {}) => { const r = await fetch(BASE + path, { method: "POST", headers, body: JSON.stringify(body) }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; };
let place = 0;
// 10 s of sound.
const WAV = Buffer.alloc(44 + 320_000); WAV.write("RIFF", 0); WAV.writeUInt32LE(36 + 320_000, 4); WAV.write("WAVEfmt ", 8); WAV.writeUInt32LE(16, 16); WAV.writeUInt16LE(1, 20); WAV.writeUInt16LE(1, 22); WAV.writeUInt32LE(16000, 24); WAV.writeUInt32LE(32000, 28); WAV.writeUInt16LE(2, 32); WAV.writeUInt16LE(16, 34); WAV.write("data", 36); WAV.writeUInt32LE(320_000, 40);
async function phone(src = "ar", place0) {
  const id = `p${++place}`, at = place0 ?? await post("/v1/locate", { lat: 10 + place, lon: 10, create: true, stats: false }, { "x-device-id": id });
  if (!at.session) return { at };
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${at.session}/ws?device=${id}&canHost=1&lang=en&src=${src}`), notices = [], sounds = [], hosts = [];
  ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "sound") sounds.push(m.ok); if (m.type === "role") hosts.push(m.role); if (m.type === "notice") notices.push(m.code); };
  await new Promise((ok) => (ws.onopen = ok)); await sleep(200);
  return { at, notices, sounds, hosts, piece: (o) => post(`/v1/session/${at.session}/text`, { sec: 10, ...o }, { "x-device-id": id }), close: () => ws.close(), say: (text = "اتقوا الله عباد الله") => post(`/v1/session/${at.session}/text`, { text, sec: 10, poor: false }, { "x-device-id": id }),
           sound: async () => { const r = await fetch(`${BASE}/v1/session/${at.session}/audio`, { method: "POST", headers: { "x-device-id": id }, body: WAV }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; } };
}
const zones = ["Pacific/Kiritimati", "Pacific/Niue", "Europe/Berlin", "America/New_York", "Asia/Tokyo"], now = Date.now();
const shut = zones.find((z) => !localDay(now, z).friday), today = localDay(now, shut).date;

let stop = await server({ TEST_ZONE: shut });
try {
  // Every day until the owner says otherwise.
  const every = await phone();
  check(every.at.open === true && (await every.say()).status === 200, `every day is not open: ${JSON.stringify(every.at)}`);
  check((await post("/v1/admin/open", { everyDay: false })).status === 401, "a stranger can choose the days");
  check((await post("/v1/admin/open", { everyDay: false }, { "x-admin-key": KEY })).everyDay === false, "the owner cannot choose Fridays only");
  check((await every.say()).code === "closed", "a running khutbah goes on after the switch to Fridays only"); every.close();
  calls = 0;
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
  await post("/v1/admin/open", { everyDay: true }, { "x-admin-key": KEY });
  check((await phone()).at.open === true, "every day is not open again");
} finally { await stop(); }

stop = await server({ OPEN_ALWAYS: "1", MAX_KHUTBAH_MS: "4000", NEW_KHUTBAH_MS: "6000", DAILY_BUDGET_USD: "1", SESSION_BUDGET_USD: "100" });
try {
  const a = await phone();
  check((await a.say()).status === 200, "a khutbah does not begin");
  check((await a.sound()).status === 410, "Arabic sound is accepted");
  const old = await phone("auto"); check((await old.sound()).status === 410, "sound without a language (old app) is accepted"); old.close();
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
// Turkish written by the phone, an old app that sends sound, and who takes over.
stop = await server({ OPEN_ALWAYS: "1", DAILY_BUDGET_USD: "100", SESSION_BUDGET_USD: "100" });
try {
  tokens = 10; calls = 0;
  const t = await phone("tr");
  check((await t.piece({ text: "Aziz kardeşlerim, Allah'tan korkun.", poor: false, unclear: true })).status === 200, "Turkish text from the phone is refused");
  await sleep(1500); check(calls > 0, "Turkish text is not translated");
  check(!t.sounds.includes(false), "only a warning, but the text stops");
  await t.piece({ text: "", poor: true, unclear: true, stop: true }); await sleep(300);
  check(t.sounds.at(-1) === false, "the phone says stop, but the text goes on");
  await t.piece({ text: "Aziz kardeşlerim, namazı kılın ve zekatı verin.", poor: false }); await sleep(300);
  check(t.sounds.at(-1) === true, "clear speech does not start the text again");
  t.close();
  const old = await phone("auto"), reader = await phone("ar", old.at), turk = await phone("tr", old.at);
  check(old.hosts.at(-1) === "host" && reader.hosts.at(-1) === "reader", "the first phone does not translate");
  check((await old.sound()).status === 410, "an old app may send Arabic sound"); await sleep(300);
  check(old.hosts.at(-1) === "reader" && reader.hosts.at(-1) === "host", `nobody takes over from an old app: ${old.hosts} / ${reader.hosts}`);
  check((await reader.say()).status === 200, "the phone that took over cannot translate");
  // Of those who wait, one with the same language goes first, not the one that came first.
  const late = await phone("ar", old.at); reader.close(); await sleep(35_000);
  check(late.hosts.at(-1) === "host" && turk.hosts.at(-1) === "reader", `a phone for another language takes over: ${late.hosts} / ${turk.hosts}`);
  old.close(); turk.close(); late.close();
} finally { await stop(); }
// Sound has its own limit; Arabic text goes on when it is reached.
stop = await server({ OPEN_ALWAYS: "1", PRICE_STT_PER_MIN: "6", DAILY_BUDGET_USD: "100", SESSION_BUDGET_USD: "100" });
try {
  tokens = 10;
  const t = await phone("tr"), first = await t.sound(); check(first.status === 200, `a Turkish khutbah does not begin: ${JSON.stringify(first)}`);
  check((await t.sound()).status === 200 && (await t.sound()).status === 200, "Turkish breaks off too early");
  const u = await phone("tr"); check((await u.sound()).code === "limit", "the money for sound is overspent");
  check((await t.sound()).code === "limit", "a running khutbah overspends the money for sound");
  const v = await phone(); check((await v.say()).status === 200, "Arabic stops when the money for sound is gone");
  t.close(); u.close(); v.close();
} finally { await stop(); }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: Fridays, 90 minutes, sound, money");
process.exit(errors.length ? 1 : 0);
