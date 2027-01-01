// A mosque's screen that shows two languages: both arrive together, English
// with another one costs no further request, and nobody else can ask for two.
// Against the real server code.
//   node sim/two.mjs
import http from "node:http";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8885, AI = 8886, BASE = `http://127.0.0.1:${PORT}`, sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
const asked = [], LATIN = { واحد: "one", اثنان: "two", ثلاثة: "three" };
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  const m = JSON.parse(Buffer.concat(parts)).messages, system = m[0].content, user = JSON.parse(m[1].content);
  let o;
  if (Array.isArray(user)) { const l = system.match(/into ([A-Za-z]+)/)[1]; asked.push(l); o = { t: user.map((x) => `${l}:${x.en}`) }; }
  else {
    const other = /"other" is the same sentence in natural ([A-Za-z]+)/.exec(system); asked.push(other ? `en+${other[1]}` : "en");
    o = { segments: [{ arabic: user.pending, english: `E:${LATIN[user.pending]}`, isQuran: false, ...(other ? { other: `${other[1]}:E:${LATIN[user.pending]}` } : {}) }], remainder: "" };
  }
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(o) } }], usage: { prompt_tokens: 1, completion_tokens: 1 } }));
}).listen(AI, "127.0.0.1");
const dir = mkdtempSync(join(tmpdir(), "khutba-two-")), file = join(dir, "vars");
writeFileSync(file, Object.entries({ OPEN_ALWAYS: "1", STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, AI_RETRY_MS: "50" }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
const server = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9343", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
  { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }

async function joins(session, id, query) {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${session}/ws?device=${id}&src=ar&${query}`), me = { ws, segs: [], backlogs: 0 };
  ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "backlog") { me.segs = m.segments; me.backlogs++; } if (m.type === "segments") me.segs.push(...m.segments); };
  await new Promise((ok) => (ws.onopen = ok)); await sleep(300);
  return me;
}
const imam = "phone-imam-0123456789";
const say = async (s, text) => { const r = (await fetch(`${BASE}/v1/session/${s}/text`, { method: "POST", headers: { "x-device-id": imam }, body: JSON.stringify({ sec: 10, poor: false, text }) })).status; await sleep(300); return r; };
const pairs = (p) => p.segs.map((s) => `${s.english}|${s.second}`).join(" ");
try {
  const s = "two-languages-0001";
  await joins(s, imam, "canHost=1&lang=en");
  const tv = await joins(s, "tv-screen-0123456789", "canHost=0&ch=tv&lang=de&second=en");
  check((await say(s, "واحد")) === 200, "the text is refused");
  check(pairs(tv) === "German:E:one|E:one", `German and English: ${pairs(tv)}`);
  check(asked.join() === "en+German", `one request for both, not ${asked}`);
  // A phone must not get a second language, and sees no trace of it.
  const phone = await joins(s, "reader-phone-01234", "canHost=0&ch=web&lang=de&second=fr");
  check(phone.segs.length === 1 && !("second" in phone.segs[0]), `a phone got two: ${JSON.stringify(phone.segs)}`);
  // Another pair while it runs: what was before comes in both.
  asked.length = 0; tv.ws.send(JSON.stringify({ type: "lang", value: "tr", second: "fr" })); await sleep(500);
  check(pairs(tv) === "Turkish:E:one|French:E:one", `Turkish and French: ${pairs(tv)}`);
  await say(s, "اثنان");
  check(pairs(tv).endsWith("Turkish:E:two|French:E:two") && tv.segs.length === 2, `new text: ${pairs(tv)}`);
  // One again; the same twice; nonsense.
  tv.ws.send(JSON.stringify({ type: "lang", value: "de" })); await sleep(300);
  check(tv.segs.length === 2 && tv.segs.every((x) => !("second" in x) && x.english.startsWith("German:")), `one again: ${pairs(tv)}`);
  tv.ws.send(JSON.stringify({ type: "lang", value: "de", second: "de" })); await sleep(300);
  check(tv.segs.every((x) => !("second" in x)), "the same language twice");
  tv.ws.send(JSON.stringify({ type: "lang", value: "de", second: { a: 1 } })); await sleep(300);
  check(tv.segs.every((x) => !("second" in x)), "nonsense as the second language");
  // English first, German below: still one request.
  phone.ws.close(); tv.ws.send(JSON.stringify({ type: "lang", value: "en", second: "de" })); await sleep(400);
  asked.length = 0; await say(s, "ثلاثة");
  check(pairs(tv).endsWith("E:three|German:E:three") && asked.join() === "en+German", `English first: ${pairs(tv)}, ${asked}`);
} catch (e) { errors.push(String(e.stack ?? e)); }
try { process.kill(-server.pid); } catch { /* gone */ }
console.log(errors.length ? `FAILED\n${errors.join("\n")}` : "OK: two languages on one screen");
process.exit(errors.length ? 1 : 0);
