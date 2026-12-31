// Verses a phone finds itself in a Turkish khutbah: they stand where they were
// recited, in the verified words of every language, and never reach the AI.
// Against the real server code.
//   node sim/verses.mjs
import http from "node:http";
import fs from "node:fs";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8887, AI = 8888, BASE = `http://127.0.0.1:${PORT}`, sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
let down = false; const asked = [];
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  const text = JSON.parse(Buffer.concat(parts)).messages[1].content, user = JSON.parse(text); asked.push(text);
  if (down) { s.statusCode = 500; return s.end("outage"); }
  const o = Array.isArray(user) ? { t: user.map((x) => `T:${x.en}`) } : { segments: user.flush ? [{ arabic: user.pending, english: `E:${user.pending}`, isQuran: false }] : [], remainder: user.flush ? "" : user.pending };
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(o) } }], usage: { prompt_tokens: 1, completion_tokens: 1 } }));
}).listen(AI, "127.0.0.1");
const dir = mkdtempSync(join(tmpdir(), "khutba-verses-")), file = join(dir, "vars");
writeFileSync(file, Object.entries({ OPEN_ALWAYS: "1", STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, HOST_GRACE_MS: "300", AI_RETRY_MS: "50" }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
const server = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9342", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
  { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }

const quran = (l) => JSON.parse(fs.readFileSync(new URL(`../public/assets/quran/${l}.json`, import.meta.url), "utf8"));
const ar = quran("ar").ar, en = quran("en"), de = quran("de"), at = (s, a) => ar.slice(0, s - 1).reduce((n, l) => n + l.length, 0) + a - 1;
async function joins(session, id, lang, canHost) {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${session}/ws?device=${id}&canHost=${canHost ? 1 : 0}&lang=${lang}&src=tr`), me = { ws, segs: [] };
  ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "backlog") me.segs = m.segments; if (m.type === "segments") me.segs.push(...m.segments); };
  await new Promise((ok) => (ws.onopen = ok)); await sleep(300);
  return me;
}
const say = async (s, body, id, h = {}) => (await fetch(`${BASE}/v1/session/${s}/text`, { method: "POST", headers: { "x-device-id": id, ...h }, body: JSON.stringify({ sec: 10, poor: false, ...body }) })).status;
const imam = "phone-imam-0123456789", spare = "phone-spare-0123456789";
try {
  const s = "verses-test-000001", i = await joins(s, imam, "en", true), r = await joins(s, "reader-german-01234", "de", false);
  check((await say(s, { text: "Allah şöyle buyuruyor" }, imam)) === 200 && i.segs.length === 0, "an unfinished sentence is translated at once");
  check((await say(s, { text: "ayette", verses: ["94:1", "94:2", "94:3"] }, imam, { "x-chunk-id": "c1" })) === 200, "verses are refused");
  await say(s, { text: "ayette", verses: ["94:1", "94:2", "94:3"] }, imam, { "x-chunk-id": "c1" });   // sent again
  await sleep(300);
  check(i.segs.length === 2 && i.segs[0].arabic === "Allah şöyle buyuruyor ayette" && i.segs[1].verse === "94:1-3" && i.segs[1].isQuran, `order: ${JSON.stringify(i.segs)}`);
  check(i.segs[1]?.english === en.slice(at(94, 1), at(94, 1) + 3).join(" ") && i.segs[1]?.arabic === ar[93].slice(0, 3).join(" "), "not the verified words");
  check(r.segs[1]?.english === de.slice(at(94, 1), at(94, 1) + 3).join(" "), `German: ${r.segs[1]?.english}`);
  // It goes on, and the last verse is heard twice.
  await say(s, { text: "", verses: ["94:3", "94:4"] }, imam); await sleep(200);
  check(i.segs.length === 3 && i.segs[2].verse === "94:4", `twice: ${i.segs[2]?.verse}`);
  await say(s, { text: "", verses: ["200:1", "2:999"] }, imam); check(i.segs.length === 3, "a verse that does not exist");
  check((await say(s, { text: "", verses: ["x"] }, imam)) === 400 && (await say(s, { text: "", verses: Array(40).fill("1:1") }, imam)) === 400, "nonsense is taken");
  // The AI is down: verse and sentence wait, and come in their order.
  down = true; await say(s, { text: "Kardeşlerim", verses: ["16:90"] }, imam); await sleep(200);
  check(i.segs.length === 3, "a verse before its sentence");
  down = false; await say(s, { text: "" }, imam); await sleep(300);
  check(i.segs.length === 5 && i.segs[3].arabic === "Kardeşlerim" && i.segs[4].verse === "16:90", `after the outage: ${JSON.stringify(i.segs.slice(3))}`);
  // Late reader in another language: only the speech is translated.
  asked.length = 0; const late = await joins(s, "reader-french-01234", "fr", false); await sleep(600);
  check(late.segs.length === 5 && late.segs[4].english === quran("fr")[at(16, 90)] && late.segs[0].english.startsWith("T:"), `late: ${JSON.stringify(late.segs.map((x) => x.english?.slice(0, 40)))}`);
  check(!asked.some((t) => t.includes(en[at(16, 90)].slice(0, 30))), "a verse went to the AI");
  // Another phone takes over and repeats what it still remembers.
  const b = await joins(s, spare, "en", true); i.ws.close(); await sleep(1200);
  await say(s, { text: "", verses: ["16:90"] }, spare); await sleep(200); check(b.segs.length === 5, "the new phone repeats a verse");
} catch (e) { errors.push(String(e?.stack ?? e)); }
try { process.kill(-server.pid); } catch { /* gone */ }
console.log(errors.length ? `VERSES FAILED\n${errors.join("\n")}` : "verses: ok");
process.exit(errors.length ? 1 : 0);
