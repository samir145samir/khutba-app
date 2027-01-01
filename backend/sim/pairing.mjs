// A phone paired with the TV of the mosque: nobody else can write on that
// screen, whatever place they claim. Against the real server code.
//   node sim/pairing.mjs            (KEEP=1: the server stays for a look at the page)
import http from "node:http";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8881, AI = 8882, BASE = `http://127.0.0.1:${PORT}`, sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const errors = [], check = (ok, what) => { if (!ok) errors.push(what); };
http.createServer(async (q, s) => {
  const parts = []; for await (const c of q) parts.push(c);
  const user = JSON.parse(JSON.parse(Buffer.concat(parts)).messages[1].content);
  s.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ segments: [{ arabic: user.pending, english: "A sentence.", isQuran: false }], remainder: "" }) } }], usage: { prompt_tokens: 1, completion_tokens: 1 } }));
}).listen(AI, "127.0.0.1");
const dir = mkdtempSync(join(tmpdir(), "khutba-pairing-")), file = join(dir, "vars");
writeFileSync(file, Object.entries({ OPEN_ALWAYS: "1", STT_API_KEY: "x", TRANSLATE_API_KEY: "x", TRANSLATE_BASE_URL: `http://127.0.0.1:${AI}`, HOST_GRACE_MS: "500", EXPIRE_MS: "20000", IP_SESSIONS_PER_HOUR: process.env.KEEP ? "100" : "12" }).map(([k, v]) => `${k}=${v}`).join("\n") + "\n");
const server = spawn("npx", ["wrangler", "dev", "--env", "ci", "--port", String(PORT), "--inspector-port", "9339", "--ip", "127.0.0.1", "--env-file", file, "--persist-to", dir, "--log-level", "error"],
  { cwd: join(fileURLToPath(import.meta.url), "../.."), stdio: "ignore", detached: true, env: { ...process.env, WRANGLER_SEND_METRICS: "false" } });
for (let i = 0; i < 90; i++) { try { if ((await fetch(`${BASE}/health`)).ok) break; } catch { /* not yet */ } await sleep(700); }

const post = async (path, body, id = "x") => { const r = await fetch(BASE + path, { method: "POST", headers: { "x-device-id": id }, body: JSON.stringify(body) }); return { status: r.status, ...(await r.json().catch(() => ({}))) }; };
const code = async (c) => (await fetch(`${BASE}/v1/code?c=${c}`)).json();
const here = { lat: 40, lon: 10 }, locate = (id, more = {}) => post("/v1/locate", { ...here, create: true, place: "Testmoschee", mosque: true, stats: false, ...more }, id);
async function joins(session, id, canHost = true) {
  const ws = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${session}/ws?device=${id}&canHost=${canHost ? 1 : 0}&lang=en&src=ar`), got = [];
  ws.onmessage = (e) => got.push(JSON.parse(e.data));
  await new Promise((ok) => (ws.onopen = ok)); await sleep(300);
  return { got, ws, role: () => got.filter((m) => m.type === "role").at(-1)?.role, has: (t) => got.some((m) => m.type === t),
           say: async () => (await post(`/v1/session/${session}/text`, { text: "اتقوا الله عباد الله", sec: 10, poor: false }, id)).status };
}
const phone = (n) => `phone-${n}-0123456789abcdef`, [imam, spare, thief, other] = ["imam", "spare", "thief", "other"].map(phone);
try {
  // Before: the stranger comes first and the TV shows it.
  const place = (await post("/v1/screen", here, imam)).code;
  const early = (await locate(thief)).session, t1 = await joins(early, thief);
  check(t1.role() === "host" && (await code(place)).session === early, "an unpaired TV does not work as before");

  // Pairing.
  check((await post("/v1/tv/code", { code: "ffffff" })).status === 404, "a code for an address that does not exist");
  const tv = await post("/v1/tv/code", { code: place });
  check(/^[0-9A-F]{6}$/.test(tv.id) && /^\d{6}$/.test(tv.digits) && tv.key.length > 60 && tv.phones === 0 && tv.at === place, `code: ${JSON.stringify(tv)}`);
  check((await code(tv.id)).code === null, "a screen without phones has an address");
  for (const what of ["state", "clear", "done"]) check((await post(`/v1/tv/${what}`, { id: tv.id, key: "wrong" })).status === 404, `${what} without the key`);
  const second = await post("/v1/tv/code", { id: tv.id, key: tv.key });
  check(second.id === tv.id && !second.key && (await post("/v1/tv/pair", { code: tv.digits }, imam)).status === 404, "an old code still works");
  check((await post("/v1/tv/pair", { code: second.digits }, "short")).status === 400, "a phone without a real id is paired");
  check((await post("/v1/tv/pair", { code: second.digits }, imam)).ok === true, "the phone cannot be paired");
  check((await post("/v1/tv/pair", { code: second.digits }, thief)).status === 404, "a code works twice");
  const st = await post("/v1/tv/state", { id: tv.id, key: tv.key });
  check(st.phones === 1 && st.open === false, `state: ${JSON.stringify(st)}`);
  check((await code(tv.id)).session === null, "the paired TV shows the khutbah of a stranger");

  // The paired phone gets a khutbah of its own at once, also from inside the other one.
  const mine = (await locate(imam)).session, i1 = await joins(mine, imam);
  check(mine !== early && i1.role() === "host" && (await i1.say()) === 200, "the paired phone does not get its own khutbah");
  check((await post("/v1/locate", { session: early, create: true, stats: false }, imam)).session === mine, "from the khutbah of the stranger the paired phone does not find its own");
  check((await post("/v1/locate", { session: "nonsense", create: true }, imam)).status === 404, "a khutbah that does not exist has a place");
  let shown = await code(tv.id);
  check(shown.session === mine && shown.live, "the TV does not show its phone");
  check(JSON.stringify(shown).length < 120 && !JSON.stringify(await post("/v1/locate", { cell: [40, 10] })).includes("screens"), "the server tells about screens");

  // The stranger inside this khutbah.
  const t2 = await joins(mine, thief);
  check(t2.role() === "reader" && (await t2.say()) === 409, "a stranger records in the khutbah of the TV");
  i1.ws.close(); await sleep(1500);
  t2.ws.send('{"type":"canHost","value":true}'); t2.ws.send('{"type":"heartbeat","level":1}'); await sleep(500);
  check(t2.role() === "reader" && (await t2.say()) === 409, "a stranger takes over after the phone is gone");
  check(t2.has("elsewhere"), "the stranger is not sent elsewhere");
  const fresh = (await locate(other)).session;
  check(fresh !== mine, "without the paired phone nobody else can start a khutbah");
  shown = await code(tv.id); check(shown.session === mine && !shown.live, "the TV leaves its khutbah");
  const back = await joins(mine, imam); check(back.role() === "host" && (await back.say()) === 200, "the paired phone cannot come back");

  // The spare phone, paired in the middle of it, takes over.
  const third = await post("/v1/tv/code", { id: tv.id, key: tv.key });
  check((await post("/v1/tv/pair", { code: third.digits }, spare)).ok === true && (await locate(spare)).session === mine, "the spare phone gets another khutbah");
  const s1 = await joins(mine, spare); check(s1.role() === "reader", "the spare phone takes over too early");
  back.ws.close(); await sleep(1500);
  check(s1.role() === "host" && (await s1.say()) === 200, "the spare phone does not take over");

  // How the screen looks: set there or on its phones, the later one counts.
  const look = { lang: "de", second: "en", one: 0, two: 4.5 }, asks = (b, id) => post("/v1/tv/look", b, id), same = (a, b) => JSON.stringify({ ...a, at: 0 }) === JSON.stringify({ ...b, at: 0 });
  check((await asks({}, imam)).look === null, "a look before anyone chose one");
  for (const id of [thief, "short"]) check((await asks({ look }, id)).status === 410 && (await asks({}, id)).status === 410, "a stranger changes the screen");
  check((await post("/v1/tv/show", { id: tv.id, key: "wrong", look })).status === 404, "the look without the key of the screen");
  const byTV = await post("/v1/tv/show", { id: tv.id, key: tv.key, look });
  check(same(byTV.look, { ...look, at: 0 }) && same((await asks({}, imam)).look, byTV.look) && same((await code(tv.id)).look, byTV.look), "the phone does not see what was set on the screen");
  const screen = new WebSocket(`${BASE.replace("http", "ws")}/v1/session/${mine}/ws?device=tv-0123456789abcdef&canHost=0&lang=de&ch=tv`), told = [], toldPhone = []; screen.onmessage = (e) => told.push(JSON.parse(e.data)); s1.ws.addEventListener("message", (e) => toldPhone.push(JSON.parse(e.data)));
  await new Promise((ok) => (screen.onopen = ok)); await sleep(300);
  const byPhone = await asks({ look: { ...look, second: "de", two: 6 } }, spare); await sleep(300);
  check(byPhone.look.second === "" && byPhone.look.at > byTV.look.at, `the phone's change: ${JSON.stringify(byPhone)}`);
  check(told.some((m) => m.type === "look" && m.look.two === 6) && !toldPhone.some((m) => m.type === "look"), "the screen is not told during the khutbah");
  for (const bad of [{ ...look, lang: "xx" }, { ...look, two: 99 }, { ...look, one: "4" }, { lang: "de" }, "x"]) check((await asks({ look: bad }, imam)).status === 400, `nonsense is kept: ${JSON.stringify(bad)}`);
  check((await asks({}, imam)).look.at === byPhone.look.at, "nonsense changed the look"); screen.close();

  // In another mosque it is a phone like any other.
  const far = (await locate(imam, { lat: 41 })).session, f = await joins(far, thief);
  check(far !== mine && f.role() === "host" && (await code(tv.id)).session === mine, "the TV shows a khutbah from another mosque");

  // Pairing in the middle of the khutbah: the TV takes it over, nobody loses the text.
  const screenAt = async (lat) => { const c = (await post("/v1/screen", { lat, lon: 10 }, other)).code; return { home: c, ...(await post("/v1/tv/code", { code: c })) }; };
  const pairs = async (tv, id, session) => { const c = await post("/v1/tv/code", { id: tv.id, key: tv.key }); return post("/v1/tv/pair", { code: c.digits, session }, id); };
  const tv2 = await screenAt(42), run2 = (await locate(phone("a"), { lat: 42 })).session, a = await joins(run2, phone("a")), b = await joins(run2, phone("b")), watch = await joins(run2, phone("w"));
  await a.say(); check(b.role() === "reader", "two phones record");
  check((await code(tv2.id)).code === null && (await pairs(tv2, phone("a"), run2)).taken === true, "the TV does not take over the running khutbah");
  check((await code(tv2.id)).session === run2 && (await a.say()) === 200, "pairing in the middle leaves the TV empty");
  a.ws.close(); await sleep(1500); check(b.role() === "reader" && watch.role() === "reader", "a stranger who was there takes over after the pairing");
  check((await pairs(tv2, phone("b"), run2)).taken === true && b.role() === "host" && (await b.say()) === 200, "a phone paired in the emergency does not go on");
  // Who wants to connect gets the open address, and the TV opened there shows its code. Nobody else makes it do that.
  check(!(await code(tv2.home)).ask, "a TV shows a code nobody asked for");
  check((await post("/v1/screen", { lat: 42, lon: 10, pair: true }, phone("a"))).code === tv2.home && (await code(tv2.home)).ask, "the TV does not show the code by itself");
  check((await post("/v1/screen", { lat: 42, lon: 10 }, phone("a"))).code === tv2.id && (await post("/v1/screen", { lat: 42, lon: 10 }, other)).code === tv2.home, "a paired phone hands out the open address");
  // Others have written there too: the TV must not show that.
  const tv3 = await screenAt(43), run3 = (await locate(thief, { lat: 43 })).session, x = await joins(run3, thief), y = await joins(run3, phone("y"));
  await x.say(); x.ws.close(); await sleep(1500); await y.say();
  check((await pairs(tv3, phone("y"), run3)).taken === false && (await code(tv3.id)).session === null, "the TV takes over the text of a stranger");
  check((await code(tv3.id)).other === true, "the TV does not say that somebody else translates");
  // Readers by location stay with the khutbah that was first.
  const own3 = (await post("/v1/locate", { session: run3, create: true, stats: false }, phone("y"))).session, z = await joins(own3, phone("y")); await z.say();
  const near = (await post("/v1/locate", { cell: [43, 10] })).near.map((k) => k.session);
  check(own3 !== run3 && (near.length === 1) === ((await code(tv3.home)).session === near[0]), `readers see ${near.length} khutbahs`);
  check((await code(tv3.id)).session === own3, "the TV does not show its own phone");

  // Strangers on the Wi-Fi use up what one connection may open: not for paired phones.
  let refused = 0; for (let i = 0; i < 20; i++) if ((await locate(phone("z") + i, { lat: -50 + i })).status === 429) refused++;
  check(refused > 0, "one connection opens any number of khutbahs");
  const tv4 = await screenAt(44); await pairs(tv4, imam);
  const run4 = (await locate(imam, { lat: 44 })).session; check(!!run4, "strangers on the Wi-Fi keep the paired phone from starting");

  // Long after the end: whoever is still connected cannot take the khutbah.
  const m4 = await joins(run4, imam), late = await joins(run4, thief, false); await m4.say(); m4.ws.close();
  for (let i = 0; i < 30 && !late.has("reset"); i++) { late.ws.send('{"type":"heartbeat","level":1}'); await sleep(1000); }
  check(late.has("reset"), "the khutbah is not forgotten");
  late.ws.send('{"type":"canHost","value":true}'); await sleep(500);
  check(late.role() !== "host" && (await late.say()) === 409, "a stranger records in the forgotten khutbah of the TV");
  const m5 = await joins((await locate(imam, { lat: 44 })).session, imam); check(m5.role() === "host" && (await m5.say()) === 200, "the paired phone cannot begin again");

  // The page.
  const page = await fetch(`${BASE}/tv/${tv.id}`); check(page.status === 200 && (await page.text()).includes(`"code":"${tv.id}"`), "the paired TV has no page of its own");
  check((await fetch(`${BASE}/j/${tv.id}`)).status === 200, "the QR code of the paired TV leads nowhere");

  // Guessing, then forgetting.
  let tries = 0, last = 0; while (!process.env.KEEP && last !== 429 && tries < 30) { last = (await post("/v1/tv/pair", { code: String(100000 + tries++) }, thief)).status; }
  check(tries <= 11, `a stranger can try ${tries} codes`);
  check((await post("/v1/tv/clear", { id: tv.id, key: tv.key })).ok === true && (await code(tv.id)).code === null, "the TV cannot forget its phones");
  check((await joins(mine, imam)).role() !== "host", "a phone that was unpaired still records there");
} catch (e) { errors.push(String(e.stack ?? e)); }
for (const e of errors) console.log(`✗ ${e}`);
console.log(errors.length ? "FAILED" : "OK: only paired phones write on the TV");
if (process.env.KEEP) await sleep(1e9);
try { process.kill(-server.pid); } catch { /* gone */ }
process.exit(errors.length ? 1 : 0);
