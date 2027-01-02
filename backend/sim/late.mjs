// A khutbah written down without internet and handed in afterwards (late.ts),
// against the real server code: nothing missing, nothing twice, verses in
// their place, in the phone's language, and never more than its share of money.
//   node sim/late.mjs
import http from "node:http";
import fs from "node:fs";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8867, AI = 8868, BASE = `http://127.0.0.1:${PORT}`, sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
let down = false, useless = false;
// Translates finished sentences, keeps the unfinished one.
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  if (down) { s.statusCode = 500; return s.end("outage"); }
  const user = JSON.parse(JSON.parse(Buffer.concat(parts)).messages[1].content);
  let o;
  if (Array.isArray(user)) o = { t: user.map((x) => `de:${x.o}`) };
  else {
    const all = user.pending.split(".").map((x) => x.trim()); let rest = all.pop();
    if (user.flush && rest) { all.push(rest); rest = ""; }
    // Every second one comes without the other language, as it happens.
    o = useless ? {} : { segments: all.filter(Boolean).map((a, i) => ({ arabic: a, english: `en:${a}`, isQuran: false, ...(i % 2 ? {} : { other: `de:${a}` }) })), remainder: rest };
  }
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify(o) } }], usage: { prompt_tokens: 3000, completion_tokens: 0 } }));
}).listen(AI, "127.0.0.1");
const dir = mkdtempSync(join(tmpdir(), "khutba-late-")), file = join(dir, "vars");
writeFileSync(file, Object.entries({ ADMIN_KEY: "test-key", STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, LATE_BUDGET_USD: "0.12" }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
const server = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9347", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
  { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }

let phone = 0;
const late = async (body) => { const r = await fetch(`${BASE}/v1/late`, { method: "POST", headers: { "x-device-id": `phone-late-${phone}` }, body: JSON.stringify({ src: "tr", lang: "de", before: [], final: false, ...body }) }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; };
/** The way the app does it (Late.swift). */
async function all(pieces, before = []) {
  let waiting = pieces.map((p) => ({ sec: 20, poor: false, ...p })); const got = [];
  for (let i = 0; waiting.length && i < 200; i++) {
    const n = Math.min(3, waiting.length), r = await late({ pieces: waiting.slice(0, n), before: [...before, ...got].slice(-15), final: n === waiting.length });
    if (r.status !== 200) { errors.push(`refused: ${r.status}`); break; }
    got.push(...r.segments); waiting = [...(r.rest ? [{ text: r.rest, sec: 0, poor: false }] : []), ...waiting.slice(n)];
  }
  return got;
}
const word = (n) => "kelime" + [...String(n)].map((c) => "abcdefghij"[c]).join("");
try {
  // 300 words in pieces that end anywhere, a sentence every 7 words.
  const words = Array.from({ length: 300 }, (_, i) => word(i) + (i % 7 === 6 ? "." : "")), pieces = [];
  for (let i = 0; i < words.length; i += 11) pieces.push({ text: words.slice(i, i + 11).join(" ") });
  const got = await all(pieces), text = got.map((s) => s.arabic).join(" ").split(/\s+/);
  check(text.join(" ") === words.map((w) => w.replace(".", "")).join(" "), `words missing, twice or in the wrong order: ${text.length} of ${words.length}`);
  check(got.every((s) => s.english === `de:${s.arabic}` && !("other" in s)), `not in German: ${JSON.stringify(got.find((s) => s.english !== `de:${s.arabic}`))}`);
  // What the live khutbah had already is not translated again.
  phone++;
  const had = [{ arabic: words.slice(0, 7).join(" ") }], more = await all([{ text: words.slice(0, 14).join(" ") }], had);
  check(more.length === 1 && more[0].arabic.startsWith(word(7)), `twice: ${JSON.stringify(more)}`);
  // Verses stand in their place, in the verified words.
  const de = JSON.parse(fs.readFileSync(new URL("../public/assets/quran/de.json", import.meta.url), "utf8"));
  const v = await all([{ text: "Allah buyuruyor" }, { text: "ayette", verses: ["1:1", "1:2"] }, { text: "Kardeşlerim" }]);
  check(v.length === 3 && v[0].arabic === "Allah buyuruyor ayette" && v[1].verse === "1:1-2" && v[1].english === de.slice(0, 2).join(" ") && v[2].arabic === "Kardeşlerim", `verses: ${JSON.stringify(v)}`);
  // An outage is told, text the AI cannot handle shows as it was said.
  phone++;
  down = true; check((await late({ pieces: [{ text: "Bir cümle.", sec: 5 }], final: true })).status === 502, "an outage is not told"); down = false;
  useless = true; const u = await late({ pieces: [{ text: "Bir cümle.", sec: 5 }], final: true }); useless = false;
  check(u.status === 200 && u.segments.length === 1 && u.segments[0].arabic.startsWith("Bir") , `useless answer: ${JSON.stringify(u)}`);
  for (const bad of [{ pieces: [] }, { pieces: [{ text: 1, sec: 1 }] }, { pieces: Array(9).fill({ text: "a", sec: 1 }) }, { pieces: [{ text: "a", sec: 1 }], src: "xxx" }]) check((await late(bad)).status === 400, `nonsense is taken: ${JSON.stringify(bad).slice(0, 60)}`);
  // The owner's switch counts here too, and the money for this is limited.
  const stop = (on) => fetch(`${BASE}/v1/admin/stop`, { method: "POST", headers: { "x-admin-key": "test-key" }, body: JSON.stringify({ on }) });
  await stop(true); check((await late({ pieces: [{ text: "Bir.", sec: 5 }] })).status === 503, "goes on although stopped"); await stop(false);
  let n = 0, r = { status: 200 }; while (r.status === 200 && n < 120) { if (n % 25 === 0) phone++; r = await late({ pieces: [{ text: "Bir cümle daha.", sec: 5 }], final: true }); n++; }
  check(r.status === 503 || r.status === 429, `no limit after ${n} requests`);
  console.log(`limit: ${r.status} ${r.code ?? r.error} after ${n} more requests`);
} finally { try { process.kill(-server.pid); } catch { /* gone */ } }
console.log(errors.length ? `FAILED\n  ${errors.join("\n  ")}` : "OK: written without internet, translated afterwards");
process.exit(errors.length ? 1 : 0);
