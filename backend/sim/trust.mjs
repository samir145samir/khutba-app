// People who find the khutbah by location: phones that are known in a mosque go
// before strangers, a khutbah returns to its phone, and a block hits whoever
// wrote the text. Against the real server code.
//   node sim/trust.mjs
import http from "node:http";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8883, AI = 8884, WEEK = 1500, BASE = `http://127.0.0.1:${PORT}`, sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  const user = JSON.parse(JSON.parse(Buffer.concat(parts)).messages[1].content);
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ segments: [{ arabic: user.pending, english: "A sentence.", isQuran: false }], remainder: "" }) } }], usage: { prompt_tokens: 1, completion_tokens: 1 } }));
}).listen(AI, "127.0.0.1");
const dir = mkdtempSync(join(tmpdir(), "khutba-trust-")), file = join(dir, "vars");
writeFileSync(file, Object.entries({ OPEN_ALWAYS: "1", ADMIN_KEY: "k", STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, HOST_GRACE_MS: "500", IP_SESSIONS_PER_HOUR: "100", PASS_WEEK_MS: String(WEEK), PASS_SEC: "10", OWNER_SEC: "10" }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
const server = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9340", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
  { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }

const post = async (path, body, id = "x", h = {}) => { const r = await fetch(BASE + path, { method: "POST", headers: { "x-device-id": id, ...h }, body: JSON.stringify(body) }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; };
const locate = async (id, lat, more = {}) => (await post("/v1/locate", { lat, lon: 10, create: true, place: "Testmoschee", mosque: true, stats: false, ...more }, id)).session;
const near = async (lat, more = {}) => (await post("/v1/locate", { cell: [lat, 10], ...more }, "reader")).near;
async function joins(session, id, canHost = true) {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${session}/ws?device=${id}&canHost=${canHost ? 1 : 0}&lang=en&src=ar`), got = [];
  ws.onmessage = (e) => got.push(JSON.parse(e.data));
  await new Promise((ok) => (ws.onopen = ok)); await sleep(300);
  return { got, ws, role: () => got.filter((m) => m.type === "role").at(-1)?.role,
           say: async (n = 1) => { let s = 0; while (n--) s = (await post(`/v1/session/${session}/text`, { text: "اتقوا الله عباد الله", sec: 12, poor: false }, id)).status; return s; } };
}
const phone = (n) => `phone-${n}-0123456789abcdef`, [imam, spare, thief] = ["imam", "spare", "thief"].map(phone);
/** Three weeks of translating in one mosque. */
async function learn(id, lat) {
  let passes = [];
  for (let i = 0; i < 3; i++) {
    const s = await locate(id, lat, { passes }), p = await joins(s, id); await p.say();
    const r = await post("/v1/pass", { session: s, passes }, id); if (r.pass) passes = [r.pass];
    p.ws.close(); await sleep(WEEK);
  }
  return passes;
}
try {
  // No pass for free.
  const s0 = await locate(thief, 30), t0 = await joins(s0, thief);
  check((await post("/v1/pass", { session: s0 }, thief)).status === 409, "a pass without translating");
  await t0.say(); check(!!(await post("/v1/pass", { session: s0 }, thief)).pass && (await post("/v1/pass", { session: s0 }, spare)).status === 409, "passes go to the wrong phone");

  const passes = await learn(imam, 40);
  check(passes.length === 1 && passes[0].length < 400, "the phone gets no pass");

  // The stranger comes first, then the known phone.
  const bad = await locate(thief, 40), t1 = await joins(bad, thief); await t1.say();
  check((await near(40)).some((k) => k.session === bad), "the khutbah of an unknown phone is not found");
  const mine = await locate(imam, 40, { passes }), i1 = await joins(mine, imam);
  check(mine !== bad && i1.role() === "host" && (await i1.say()) === 200, "the known phone does not get a khutbah of its own");
  let list = await near(40); check(list.length === 1 && list[0].session === mine, `readers find ${JSON.stringify(list)}`);
  list = await near(40, { choose: true }); check(list.length === 2 && list.find((k) => k.session === mine).known && !list.find((k) => k.session === bad).known, "the choice is wrong");
  check(!JSON.stringify(list).includes("phone-"), "the list gives away a phone");
  check((await locate(spare, 40)) === mine, "an unknown phone does not join the known one");

  // Stolen, changed, elsewhere.
  for (const [who, lat, p, what] of [[thief, 40, passes, "stolen"], [imam, 41, passes, "for another place"], [imam, 40, [passes[0].slice(0, -3) + "abc"], "changed"], [imam, 40, ["x", 5, null, "a.b"], "senseless"]]) {
    const s = await locate(who, lat, { passes: p }), k = (await near(lat, { choose: true })).find((e) => e.session === s);
    check(!k?.known || s === mine && what !== "for another place", `a ${what} pass is taken`);
  }

  // The stranger inside the khutbah of the known phone, after a drop.
  const t2 = await joins(mine, thief); i1.ws.close(); await sleep(1500);
  t2.ws.send('{"type":"heartbeat","level":1}'); await sleep(300);
  check(t2.role() === "host" && !(await near(40, { choose: true })).find((e) => e.session === mine).known, "somebody else counts as the known phone");
  await t2.say(); check((await locate(phone("new"), 40)) !== undefined, "no khutbah");
  const i2 = await joins(mine, imam); check(i2.role() === "host" && t2.role() === "reader" && (await t2.say()) === 409 && (await i2.say()) === 200, "the khutbah does not return to its phone");

  // The same without a pass: whoever has translated for a while gets it back.
  const s3 = await locate(spare, 50), a = await joins(s3, spare); await a.say(2); const b = await joins(s3, thief); a.ws.close(); await sleep(1500);
  check(b.role() === "host", "nobody takes over"); await b.say();
  const a2 = await joins(s3, spare); check(a2.role() === "host" && b.role() === "reader", "an unknown phone does not get its khutbah back");
  // Reported is what the stranger wrote; meanwhile the right phone records again.
  await a2.say(); check((await post("/v1/report", { session: s3, reason: "abuse" }, "reader")).ok === true, "no report");
  await post("/v1/admin/remove", { session: s3 }, "x", { "x-admin-key": "k" });
  check((await locate(thief, 51)) === null && !!(await locate(spare, 50)), "the block hits the wrong phone");
} catch (e) { errors.push(String(e.stack ?? e)); }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: known phones go first");
try { process.kill(-server.pid); } catch { /* gone */ }
process.exit(errors.length ? 1 : 0);
